#!/usr/bin/env python3
"""Initialize clean demo state inside the container and print the Demo Cheat Sheet."""
import json
import os
import subprocess
import sys
import time
import urllib.request

ROOT = '/app'
RPC_URL = os.environ.get('RPC_URL', 'http://127.0.0.1:8545')
API_URL = os.environ.get('API_URL', 'http://127.0.0.1:5000').rstrip('/')
FRONTEND_URL = 'http://127.0.0.1:5173'
PUBLIC_ANVIL_PHRASE = 'test test test test test test test test test test test junk'
DEMO_PASSWORD = os.environ.get('DEMO_PASSWORD', 'SecurePass123!')
PRELINK = os.environ.get('PRELINK_DEMO_WALLETS', '1') == '1'
TARGET_ETH_WEI = 1_000_000 * 10 ** 18
TARGET_MUSD_RAW = 1_000_000 * 10 ** 6

DEMO_WALLETS = [
    ('demo_buyer', 'Buyer (#5)', 5),
    ('demo_shop_a', 'Shop A (#6)', 6),
    ('demo_shop_b', 'Shop B (#7)', 7),
]


def http_req(method, url, body=None, token=None, timeout=10):
    data = None if body is None else json.dumps(body).encode()
    headers = {'Content-Type': 'application/json'}
    if token:
        headers['Authorization'] = f'Bearer {token}'
    req = urllib.request.Request(url, data=data, headers=headers, method=method)
    with urllib.request.urlopen(req, timeout=timeout) as res:
        raw = res.read().decode() or 'null'
        return res.status, json.loads(raw)


def wait_http(url, label, seconds=60):
    for _ in range(seconds):
        try:
            urllib.request.urlopen(url, timeout=2).read()
            return
        except Exception:
            time.sleep(1)
    raise RuntimeError(f'Timed out waiting for {label} at {url}')


def rpc(method, params=None):
    _, out = http_req('POST', RPC_URL, {'jsonrpc': '2.0', 'id': 1, 'method': method, 'params': params or []})
    if out.get('error'):
        raise RuntimeError(f"RPC {method} error: {out['error']}")
    return out['result']


def derive_wallet(index):
    pk = subprocess.check_output(
        ['cast', 'wallet', 'private-key', '--mnemonic', PUBLIC_ANVIL_PHRASE, '--mnemonic-index', str(index)],
        text=True,
    ).strip()
    addr = subprocess.check_output(
        ['cast', 'wallet', 'address', '--private-key', pk],
        text=True,
    ).strip()
    return addr, pk


def sign_message(pk, message):
    return subprocess.check_output(
        ['cast', 'wallet', 'sign', '--private-key', pk, message],
        text=True,
    ).strip()


def ensure_eth_balance(address, target_wei):
    current = int(rpc('eth_getBalance', [address, 'latest']), 16)
    if current != target_wei:
        rpc('anvil_setBalance', [address, hex(target_wei)])


def ensure_musd_balance(mock_usd_addr, address, target_raw):
    call_data = '0x70a08231' + address[2:].lower().rjust(64, '0')
    bal = int(rpc('eth_call', [{'to': mock_usd_addr, 'data': call_data}, 'latest']), 16)
    if bal < target_raw:
        deployer = rpc('eth_accounts')[0]
        diff = target_raw - bal
        mint_data = '0x40c10f19' + address[2:].lower().rjust(64, '0') + hex(diff)[2:].rjust(64, '0')
        tx_hash = rpc('eth_sendTransaction', [{'from': deployer, 'to': mock_usd_addr, 'data': mint_data}])
        for _ in range(30):
            if rpc('eth_getTransactionReceipt', [tx_hash]):
                return
            time.sleep(0.3)


def prelink_wallet(username, address, pk):
    _, login_res = http_req('POST', f'{API_URL}/api/auth/login', {'username': username, 'password': DEMO_PASSWORD})
    token = login_res['token']
    _, nonce_res = http_req('POST', f'{API_URL}/api/wallet/nonce', {'address': address}, token=token)
    sig_hex = sign_message(pk, nonce_res['message'])
    http_req('POST', f'{API_URL}/api/wallet/link', {
        'address': address,
        'signature': sig_hex,
        'nonce': nonce_res['nonce'],
    }, token=token)


def run_helper(*args):
    cmd = [sys.executable, os.path.join(ROOT, 'scripts', 'demo_helper.py'), *args]
    res = subprocess.run(cmd, env={**os.environ, 'API_URL': API_URL, 'RPC_URL': RPC_URL}, check=True, text=True, capture_output=True)
    return res.stdout.strip()


def main():
    wait_http(f'{API_URL}/api/products/categories', 'backend')
    wait_http(FRONTEND_URL, 'frontend')

    with open(os.path.join(ROOT, 'deployments', 'local.json'), encoding='utf-8') as f:
        dep = json.load(f)

    print(run_helper('prepare'), flush=True)

    derived = []
    for username, label, idx in DEMO_WALLETS:
        addr, pk = derive_wallet(idx)
        ensure_eth_balance(addr, TARGET_ETH_WEI)
        if idx == 5:
            ensure_musd_balance(dep['mockUSD'], addr, TARGET_MUSD_RAW)
        if PRELINK:
            prelink_wallet(username, addr, pk)
        derived.append((username, label, idx, addr, pk))

    print(run_helper('check'), flush=True)
    reconcile_out = run_helper('reconcile')
    print(reconcile_out, flush=True)

    admin_user = os.environ.get('E2E_ADMIN_USER', 'e2e_admin')
    admin_pw = os.environ.get('E2E_ADMIN_PASSWORD', 'E2eAdminPass#2026')
    shipper_user = os.environ.get('E2E_SHIPPER_USER', 'e2e_shipper')
    shipper_pw = os.environ.get('E2E_SHIPPER_PASSWORD', 'E2eShipperPass#2026')

    lines = [
        '',
        '========================================================================',
        '                      SLOPEE WEB3 DEMO CHEAT SHEET                      ',
        '========================================================================',
        'Web UI       : http://localhost:5173',
        'Backend API  : http://localhost:5000',
        'Anvil RPC    : http://127.0.0.1:8545   (Chain ID: 31337)',
        f"MockUSD      : {dep['mockUSD']}  (Symbol: mUSD, Decimals: 6)",
        f"EscrowMaster : {dep['escrow']}",
        f"Wallet Link  : {'PRE-LINKED (PRELINK_DEMO_WALLETS=1)' if PRELINK else 'MANUAL'}",
        '',
        '--- Demo Accounts (Password: ' + DEMO_PASSWORD + ' | PIN: 123456) ---',
    ]
    for username, label, idx, addr, pk in derived:
        lines.append(f"  {label:<12} user={username:<12} addr={addr}")
        lines.append(f"               pk={pk}")
    lines.extend([
        '',
        '--- Staff Accounts ---',
        f"  Admin        user={admin_user} / {admin_pw}",
        f"  Shipper      user={shipper_user} / {shipper_pw}",
        '',
        '--- Helper Commands (run on host) ---',
        '  docker exec slopee-test python3 /app/scripts/demo_helper.py ship <ORDER_HASH>',
        '  docker exec slopee-test python3 /app/scripts/demo_helper.py warp 31d',
        '  docker exec slopee-test python3 /app/scripts/demo_helper.py reconcile',
        '========================================================================',
        '',
    ])
    print('\n'.join(lines), flush=True)


if __name__ == '__main__':
    main()
