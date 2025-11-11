FROM python:3.13-slim

WORKDIR /app


# -r 多個函式要下載 
# RUN 執行 shell
# 複製依賴檔（先複製可以利用 Docker build cache）
COPY pyproject.toml poetry.lock* ./

# 因為我的poetry toml 有 READ.ME
COPY README.md ./

# 安裝 Poetry
RUN pip install poetry

# 禁用 Poetry 創建虛擬環境，套件直接安裝到系統 Python
# --no-root 讓 Docker能跑就行 但是無法被import使用
RUN poetry config virtualenvs.create false \
    && poetry install --no-interaction --no-ansi --no-root

# 複製專案程式碼
COPY . .

# 提示 port (無實質影響)
EXPOSE 8000

CMD ["python","Main.py"]