# Hướng dẫn Build & Chạy Slopee bằng Docker (Windows)

## 1. Yêu cầu trước khi bắt đầu

1. **Hệ điều hành**: Windows 10 hoặc Windows 11 (64-bit).
2. **Git**: Đã cài Git để clone repository.
   - *Lưu ý về xuống dòng (CRLF/LF)*: `Dockerfile` tự động chuyển đổi line ending cho các file script (`.sh`), nên bạn **không** cần đổi cấu hình `core.autocrlf` của Git trên Windows.
3. **Môi trường chạy Docker** (chọn 1 trong các cách phổ biến):
   - **Docker Desktop for Windows** (khuyến nghị dùng backend **WSL 2**, hoặc Hyper-V nếu máy không bật WSL 2).
   - Hoặc **Rancher Desktop** / **Podman Desktop** (tương thích CLI `docker`).
   - Hoặc cài **Docker Engine trực tiếp bên trong WSL 2** (Ubuntu/Debian) và chạy các lệnh trong terminal WSL 2.
   - Đảm bảo tính năng **Virtualization (ảo hóa)** đã được bật trong BIOS nếu Docker/WSL 2 yêu cầu.
4. **Tài nguyên máy**:
   - **RAM trống**: Khuyến nghị tối thiểu **4 GB** cấp cho Docker (quá trình build có biên dịch Solidity/Foundry và bundle Vite; khi chạy sẽ chạy đồng thời MySQL, Anvil, Flask và Vite).
   - **Ổ cứng trống**: Tối thiểu **8–10 GB** cho image và build cache.
   - **Internet**: Cần kết nối mạng ổn định ở lần `docker build` đầu tiên để tải base image và cài dependencies.
5. **Cổng (Ports) cần trống trên máy**:
   - `5173`: Frontend (Vite)
   - `5000`: Backend API (Flask)
   - `8545`: Blockchain cục bộ (Anvil RPC)

---

## 2. Kiểm tra Docker trước khi làm

Mở terminal bất kỳ mà bạn quen dùng (**PowerShell**, **Windows Terminal**, **Command Prompt**, **Git Bash** hoặc terminal **WSL 2**) và đảm bảo Docker daemon đang chạy:

```powershell
docker --version
docker info
```

- Nếu dùng **Docker Desktop**, hãy mở ứng dụng và chờ biểu tượng báo *Engine running* trước khi chạy lệnh.
- Nếu `docker info` báo lỗi kết nối daemon, xem mục [Xử lý sự cố thường gặp](#6-xử-lý-sự-cố-thường-gặp).

---

## 3. Các bước Build và Chạy

### Bước 1: Clone repository và vào thư mục dự án

```powershell
git clone <URL_REPO_CUA_BAN>
cd Slopee
```

Đảm bảo bạn đang đứng ở thư mục gốc của repo (nơi có file `Dockerfile`).

### Bước 2: Build Docker image

Chạy lệnh sau để build image với tên `slopee-demo`:

```powershell
docker build -t slopee-demo .
```

**Lưu ý theo từng môi trường:**
- Lần đầu build sẽ mất vài phút (tùy tốc độ mạng và CPU) để tải Ubuntu 24.04, Foundry, Node.js 22, Python 3.12, MySQL 8.0, build smart contracts và frontend. Các lần sau Docker sẽ tận dụng cache nên rất nhanh.
- `Dockerfile` sử dụng cú pháp **BuildKit** (`# syntax=docker/dockerfile:1`). Các phiên bản Docker mới đã bật sẵn BuildKit; nếu máy bạn dùng phiên bản cũ hơn và báo lỗi cú pháp, hãy bật BuildKit khi build:
  - **PowerShell**:
    ```powershell
    $env:DOCKER_BUILDKIT=1; docker build -t slopee-demo .
    ```
  - **CMD**:
    ```cmd
    set DOCKER_BUILDKIT=1 && docker build -t slopee-demo .
    ```
  - **Git Bash / WSL 2**:
    ```bash
    DOCKER_BUILDKIT=1 docker build -t slopee-demo .
    ```

### Bước 3: Khởi chạy Container

Chạy lệnh sau để tạo và khởi động container chạy nền với tên `slopee-test`:

```powershell
docker run -d --name slopee-test -p 5173:5173 -p 5000:5000 -p 8545:8545 slopee-demo
```

Giải thích nhanh:
- `-d`: Chạy container ở chế độ nền (detached).
- `--name slopee-test`: Đặt tên container là `slopee-test` để dễ thao tác về sau.
- `-p 5173:5173 -p 5000:5000 -p 8545:8545`: Ánh xạ 3 cổng dịch vụ từ container ra máy Windows.

> **Nếu một trong 3 cổng trên đang bị phần mềm khác chiếm dụng**, bạn có thể đổi cổng bên trái (cổng trên máy Windows), ví dụ `-p 5174:5173`. Tuy nhiên, nếu đổi cổng Frontend `5173`, hãy truyền thêm biến môi trường `WALLET_LINK_DOMAIN` cho khớp với tên miền/cổng mới:
> ```powershell
> docker run -d --name slopee-test -e WALLET_LINK_DOMAIN=localhost:5174 -p 5174:5173 -p 5000:5000 -p 8545:8545 slopee-demo
> ```

### Bước 4: Theo dõi log khởi tạo và lấy thông tin đăng nhập

Sau khi `docker run`, container cần khoảng **15–45 giây** (tùy cấu hình máy) để khởi động MySQL, Anvil, deploy smart contracts, khởi tạo database, bật các service và tạo dữ liệu demo.

Chạy lệnh sau để theo dõi log:

```powershell
docker logs -f slopee-test
```

Khi thấy bảng **`SLOPEE WEB3 DEMO CHEAT SHEET`** hiện ra trong terminal (chứa địa chỉ contract `MockUSD`, `EscrowMaster`, tài khoản demo, staff và private key), nghĩa là hệ thống đã sẵn sàng. Nhấn `Ctrl + C` để thoát chế độ xem log (container vẫn tiếp tục chạy nền).

---

## 4. Truy cập và sử dụng nhanh

- **Web UI**: `http://localhost:5173`
- **Backend API**: `http://localhost:5000`
- **Anvil RPC**: `http://127.0.0.1:8545` (Chain ID: `31337`)

### Lưu ý khi dùng MetaMask trên trình duyệt
1. Thêm/chọn mạng local trong MetaMask với:
   - **RPC URL**: `http://127.0.0.1:8545`
   - **Chain ID**: `31337`
   - **Currency Symbol**: `ETH`
2. Import các **Private Key** (Buyer, Shop A, Shop B) được in trong `SLOPEE WEB3 DEMO CHEAT SHEET`.
3. Import token **mUSD** theo địa chỉ `MockUSD` in trong log (6 decimals) để xem số dư mUSD.

### Chạy các lệnh hỗ trợ demo từ máy Windows
Bạn có thể gọi `demo_helper.py` bên trong container bằng `docker exec`:

- **PowerShell / CMD / WSL 2**:
  ```powershell
  docker exec slopee-test python3 /app/scripts/demo_helper.py ship <ORDER_HASH>
  docker exec slopee-test python3 /app/scripts/demo_helper.py warp 31d
  docker exec slopee-test python3 /app/scripts/demo_helper.py reconcile
  ```
- **Git Bash (MINGW/MSYS2)** — *quan trọng*: Git Bash tự động chuyển đổi các tham số bắt đầu bằng `/` thành đường dẫn Windows. Hãy thêm `MSYS_NO_PATHCONV=1` ở đầu lệnh:
  ```bash
  MSYS_NO_PATHCONV=1 docker exec slopee-test python3 /app/scripts/demo_helper.py ship <ORDER_HASH>
  ```

---

## 5. Quản lý Container hằng ngày

| Mục đích | Lệnh |
|---|---|
| Xem các container đang chạy | `docker ps` |
| Xem lại Cheat Sheet / log | `docker logs slopee-test` |
| Tạm dừng container | `docker stop slopee-test` |
| Bật lại container đã dừng | `docker start slopee-test` |
| Xóa container (để tạo mới) | `docker rm -f slopee-test` |
| Build lại image khi kéo code mới | `docker build -t slopee-demo .` |

> **Lưu ý về dữ liệu**: Mỗi lần container khởi động lại (`docker start` hoặc `docker run` mới), `entrypoint` của container sẽ tự động reset database sạch và deploy lại bộ smart contract mới để đảm bảo môi trường demo nhất quán.

---

## 6. Xử lý sự cố thường gặp

1. **Lỗi không kết nối được Docker daemon (`error during connect`, `pipe/docker_engine`, `Cannot connect to the Docker daemon`)**
   - Kiểm tra xem **Docker Desktop** (hoặc Rancher/Podman) đã mở và khởi động xong chưa.
   - Nếu bạn chạy Docker trực tiếp trong **WSL 2**, hãy kiểm tra dịch vụ Docker trong distro bằng `sudo service docker status` / `sudo service docker start`.

2. **Lỗi chiếm cổng (`Bind for 0.0.0.0:5173 failed: port is already allocated`)**
   - Một ứng dụng khác trên Windows đang dùng cổng `5173`, `5000`, hoặc `8545`.
   - Kiểm tra tiến trình đang giữ cổng bằng PowerShell/CMD:
     ```powershell
     netstat -ano | findstr :5173
     ```
   - Tắt ứng dụng đang chiếm cổng đó, hoặc đổi sang cổng host khác khi chạy `docker run` (xem hướng dẫn ở Bước 3).

3. **Lỗi thiếu bộ nhớ khi build (`exit code 137` / `Killed`)**
   - Nếu dùng **Docker Desktop (Hyper-V)**: tăng giới hạn Memory trong *Settings → Resources*.
   - Nếu dùng **WSL 2**: tạo hoặc chỉnh file `%UserProfile%\.wslconfig` để cấp thêm RAM cho WSL 2 (ví dụ `memory=6GB`), sau đó chạy `wsl --shutdown` và mở lại Docker Desktop.

4. **Build bị kẹt hoặc lỗi tải gói giữa chừng**
   - Kiểm tra lại kết nối mạng/VPN/proxy và chạy lại `docker build -t slopee-demo .` (Docker sẽ tiếp tục từ layer cache gần nhất). Nếu nghi ngờ cache lỗi, chạy `docker build --no-cache -t slopee-demo .`.
