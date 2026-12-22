# syntax=docker/dockerfile:1

# Stage 1: Foundry + Contracts (pre-install deps & compile solc 0.8.20)
FROM ubuntu:24.04 AS contracts-builder
ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates curl git bash \
    && rm -rf /var/lib/apt/lists/*
RUN curl -L https://foundry.paradigm.xyz | bash \
    && /root/.foundry/bin/foundryup
ENV PATH="/root/.foundry/bin:${PATH}"
WORKDIR /app
COPY scripts/install_contract_deps.sh scripts/install_contract_deps.sh
COPY contracts/ contracts/
COPY shared/ shared/
RUN sed -i 's/\r$//' scripts/install_contract_deps.sh \
    && chmod +x scripts/install_contract_deps.sh \
    && ./scripts/install_contract_deps.sh \
    && cd contracts && forge build

# Stage 2: Node.js 22 + Frontend
FROM ubuntu:24.04 AS frontend-builder
ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates curl gnupg \
    && curl -fsSL https://deb.nodesource.com/setup_22.x | bash - \
    && apt-get install -y --no-install-recommends nodejs \
    && rm -rf /var/lib/apt/lists/*
WORKDIR /app
COPY frontend/package*.json frontend/
RUN cd frontend && npm ci
COPY frontend/ frontend/
COPY shared/ shared/
RUN cd frontend && npm run build

# Stage 3: Python 3.12 + Backend
FROM ubuntu:24.04 AS backend-builder
ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update && apt-get install -y --no-install-recommends \
    python3 python3-venv python3-pip \
    && rm -rf /var/lib/apt/lists/*
RUN python3 -m venv /opt/venv
COPY backend/requirements.txt /tmp/requirements.txt
RUN /opt/venv/bin/pip install --no-cache-dir --upgrade pip \
    && /opt/venv/bin/pip install --no-cache-dir -r /tmp/requirements.txt

# Stage 4: Final Runtime (MySQL 8.0 + Supervisor + Foundry + Node 22 + Python 3.12)
FROM ubuntu:24.04
ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates curl gnupg git bash \
    python3 mysql-server supervisor \
    && curl -fsSL https://deb.nodesource.com/setup_22.x | bash - \
    && apt-get install -y --no-install-recommends nodejs \
    && rm -rf /var/lib/apt/lists/*

# Configure MySQL 8.0 for password auth on 127.0.0.1:3306
COPY docker/mysql-slopee.cnf /etc/mysql/mysql.conf.d/zz-slopee.cnf
RUN chmod 644 /etc/mysql/mysql.conf.d/zz-slopee.cnf \
    && mkdir -p /var/run/mysqld && chown -R mysql:mysql /var/run/mysqld /var/lib/mysql \
    && mysqld --user=mysql --daemonize --pid-file=/var/run/mysqld/mysqld.pid \
    && mysql -u root -e "\
        ALTER USER 'root'@'localhost' IDENTIFIED WITH caching_sha2_password BY 'slopee'; \
        CREATE USER IF NOT EXISTS 'root'@'127.0.0.1' IDENTIFIED WITH caching_sha2_password BY 'slopee'; \
        GRANT ALL PRIVILEGES ON *.* TO 'root'@'127.0.0.1' WITH GRANT OPTION; \
        FLUSH PRIVILEGES;" \
    && mysqladmin -u root -pslopee shutdown

WORKDIR /app

COPY --from=contracts-builder /root/.foundry /root/.foundry
COPY --from=contracts-builder /app/contracts /app/contracts
COPY --from=frontend-builder /app/frontend /app/frontend
COPY --from=backend-builder /opt/venv /opt/venv

COPY backend/ /app/backend/
COPY scripts/ /app/scripts/
COPY shared/ /app/shared/
COPY docker/ /app/docker/

RUN mkdir -p /app/deployments /app/frontend/public/deployments \
    && find /app/scripts /app/docker -type f -name '*.sh' -exec sed -i 's/\r$//' {} + \
    && find /app/scripts /app/docker -type f -name '*.sh' -exec chmod +x {} +

ENV PATH="/opt/venv/bin:/root/.foundry/bin:${PATH}"

EXPOSE 5173 5000 8545

ENTRYPOINT ["/app/docker/entrypoint.sh"]
