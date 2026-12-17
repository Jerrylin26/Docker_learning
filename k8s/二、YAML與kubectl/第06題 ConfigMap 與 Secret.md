# 第二階段｜第 6 題：ConfigMap 與 Secret

> **第一次得分：** 92 / 100　｜　**第二次得分：** 100 / 100　｜　**學習狀態：** 已通過

<details>
<summary>章節導覽</summary>

- [一、為什麼需要 ConfigMap 與 Secret？](#s1)
- [二、ConfigMap 與 Secret 的差異](#s2)
- [三、ConfigMap 與 Secret 的 YAML 結構](#s3)
- [情境 A：ConfigMap 與 Secret 選擇（15 分）](#s4)
- [情境 B：獨立撰寫 YAML（30 分）](#s5)
- [情境 C：Deployment 整合（35 分）](#s6)
- [四、env 與 envFrom 的差異](#s7)
- [五、Python 如何取得 Kubernetes 環境變數？](#s8)
- [情境 D：設定更新與 kubectl（20 分）](#s9)
- [額外問題 1：Base64 是編碼，它的用意是什麼？](#s10)
- [額外問題 2：為什麼修改 ConfigMap 不會觸發 Rollout？](#s11)
- [額外問題 3：kubectl rollout restart 到底做了什麼？](#s12)
- [額外問題 4：修改 ConfigMap 後增加 replicas 會怎樣？](#s13)
- [額外問題 5：哪些操作會觸發 Deployment Rollout？](#s14)
- [額外問題 6：Secret 更新後也需要重新部署嗎？](#s15)
- [額外問題 7：使用 Volume 掛載時也需要重新部署嗎？](#s16)
- [額外問題 8：kubectl exec 的指令格式](#s17)
- [額外問題 9：kubectl rollout restart 的指令格式](#s18)
- [額外問題 10：Docker Compose 與 Kubernetes 設定管理的關係](#s19)
- [六、完整 kubectl 指令整理](#s20)
- [七、完整整合部署 YAML](#s21)
- [八、本題曾經犯過的錯誤](#s22)
- [九、RAG 系統中的元件整合](#s23)
- [十、本題核心觀念總整理](#s24)
- [十一、目前已學會的 Kubernetes 元件分工](#s25)
- [十二、課程進度](#s26)

</details>

<a id="s1"></a>

## 一、為什麼需要 ConfigMap 與 Secret？

**假設 FastAPI RAG 系統的 Python 程式如下：**

```python
EMBEDDING_URL = "http://embedding-service:8080"
VLLM_URL = "http://vllm-service:8000"
DB_HOST = "postgres-service"
DB_PORT = "5432"
DB_PASSWORD = "demo-password"
LOG_LEVEL = "INFO"
```

如果將所有設定寫死在程式中， 未來修改資料庫密碼、模型網址或 LOG_LEVEL， 可能需要重新 Build Docker Image。

**沒有將設定與程式分離：**

```text
修改 Python 程式
    ↓
重新 Build Docker Image
    ↓
Push Image
    ↓
修改 Deployment
    ↓
重新部署 Pod
```

**使用 ConfigMap 與 Secret 注入環境變數：**

```text
修改 ConfigMap / Secret
    ↓
kubectl apply
    ↓
kubectl rollout restart
    ↓
新 Container 取得最新設定
```

不需要重新 Build Docker Image。

**ConfigMap 與 Secret 的主要目的：**

將應用程式邏輯與部署設定分離。

讓同一個 Docker Image 可以搭配不同環境的設定。

**例如：**

DEV： DB_HOST=postgres-dev LOG_LEVEL=DEBUG

PROD： DB_HOST=postgres-prod LOG_LEVEL=INFO

DEV 與 PROD 可以使用相同的 Docker Image， 但使用不同的 ConfigMap 與 Secret。

<a id="s2"></a>

## 二、ConfigMap 與 Secret 的差異

| 項目 | ConfigMap | Secret |
|----------------------|-----------|--------|
| 儲存一般設定 | 是 | 可以 |
| 儲存敏感資訊 | 不建議 | 是 |
| 儲存 API URL | 是 | 可以 |
| 儲存資料庫密碼 | 不建議 | 是 |
| 儲存 API Key | 不建議 | 是 |
| 注入環境變數 | 可以 | 可以 |
| 掛載成檔案 | 可以 | 可以 |
| 自動觸發 Rollout | 否 | 否 |
| 預設提供靜態資料加密 | 否 | 否* |

* Secret 是否具有靜態資料加密，

取決於 API Server 等相關安全設定。

**ConfigMap 適合儲存：**

- EMBEDDING_URL
- VLLM_URL
- DB_HOST
- DB_PORT
- LOG_LEVEL
- MAX_TOKENS
- FEATURE_ENABLED
- TIMEOUT
- MODEL_NAME

**Secret 適合儲存：**

- DB_PASSWORD
- API_KEY
- ACCESS_TOKEN
- PRIVATE_KEY
- DATABASE_URL（含帳號及密碼）
- TLS 私鑰
- SSH Private Key

**注意：**

Secret 並不是只要使用就一定安全。

**仍需搭配：**

- RBAC
- Encryption at Rest
- 適當的 Namespace 與權限管理
- Secret Management
- 避免將真實密碼提交至 Git
- 避免將敏感資訊輸出至 Logs

<a id="s3"></a>

## 三、ConfigMap 與 Secret 的 YAML 結構

### 1. ConfigMap

```yaml
apiVersion: v1
kind: ConfigMap
metadata:
  name: fastapi-config
  namespace: rag
data:
  DB_HOST: "postgres-service"
  DB_PORT: "5432"
  LOG_LEVEL: "INFO"
```

**注意：**

1. ConfigMap 使用 apiVersion: v1。
2. kind 為 ConfigMap。
3. 不需要 spec。
4. 一般文字設定直接放在 data。
5. data 的 Value 必須是字串。
6. 不需要 replicas。
7. 不需要 selector。
8. 不需要 template。

**例如：**

**錯誤：**

```yaml
data:
  DB_PORT: 5432
  MAX_TOKENS: 4096
  FEATURE_ENABLED: true
```

**正確：**

```yaml
data:
  DB_PORT: "5432"
  MAX_TOKENS: "4096"
  FEATURE_ENABLED: "true"
```

因為 ConfigMap 的 data 欄位要求字串。

一般文字以外的二進位資料， 也可以使用 ConfigMap 的 binaryData 欄位。

### 2. Secret

```yaml
apiVersion: v1
kind: Secret
metadata:
  name: fastapi-secret
  namespace: rag
type: Opaque
stringData:
  DB_PASSWORD: "demo-password"
  API_KEY: "demo-api-key"
```

**Secret 常見欄位：**

| 欄位 | 用途 |
|------------|-----------------------------|
| type | Secret 的類型 |
| Opaque | 一般用途的 Secret |
| data | Base64 編碼後的資料 |
| stringData | 直接填入原始字串 |

Secret 使用 stringData 時， 不需要自己進行 Base64 編碼。

Kubernetes API Server 會將 stringData 轉換並合併至 data 欄位。

**例如：**

```yaml
stringData:
  PASSWORD: "hello"
```

**等同於：**

```yaml
data:
  PASSWORD: aGVsbG8=
```

**注意：**

stringData 是方便建立及更新 Secret 的輸入欄位。

透過 kubectl get secret -o yaml 查詢時， 通常會看到 data，而不是原本的 stringData。

<a id="s4"></a>

## 情境 A：ConfigMap 與 Secret 選擇（15 分）

請判斷以下資料應該存放在哪種資源。

| 設定 | 正確答案 |
|--------------------|-----------|
| A-1. EMBEDDING_URL | ConfigMap |
| A-2. DB_PASSWORD | Secret |
| A-3. LOG_LEVEL | ConfigMap |
| A-4. OPENAI_API_KEY | Secret |
| A-5. MAX_TOKEN_LENGTH| ConfigMap |
| A-6. DB_HOST | ConfigMap |
| A-7. ACCESS_TOKEN | Secret |

**A-8：**

**Q：Secret 使用 Base64 編碼， 是否代表密碼已經被加密？為什麼？**

**答案：** 沒有。

Base64 是編碼，不是加密。

只要取得 Base64 編碼後的資料， 任何人都可以透過公開的解碼規則還原原始資料。

不需要任何秘密金鑰。

因此不能將 Base64 視為安全保護機制。

本情境得分：15 / 15

<a id="s5"></a>

## 情境 B：獨立撰寫 YAML（30 分）

### B-1. ConfigMap（15 分）

**需求：**

| 項目 | 需求 |
|---------------|--------------------------------|
| Name | rag-config |
| Namespace | rag |
| EMBEDDING_URL | http://embedding-service:8080 |
| VLLM_URL | http://vllm-service:8000 |
| DB_HOST | postgres-service |
| DB_PORT | 5432 |
| LOG_LEVEL | INFO |
| MAX_TOKENS | 4096 |

**完整正確 YAML：**

```yaml
apiVersion: v1
kind: ConfigMap
metadata:
  name: rag-config
  namespace: rag
data:
  EMBEDDING_URL: "http://embedding-service:8080"
  VLLM_URL: "http://vllm-service:8000"
  DB_HOST: "postgres-service"
  DB_PORT: "5432"
  LOG_LEVEL: "INFO"
  MAX_TOKENS: "4096"
```

### B-2. Secret（15 分）

**需求：**

| 項目 | 需求 |
|-------------|---------------|
| Name | rag-secret |
| Namespace | rag |
| Type | Opaque |
| DB_USERNAME | rag_user |
| DB_PASSWORD | demo-password |
| API_KEY | demo-api-key |

要求使用 stringData。

**完整正確 YAML：**

```yaml
apiVersion: v1
kind: Secret
metadata:
  name: rag-secret
  namespace: rag
type: Opaque
stringData:
  DB_USERNAME: "rag_user"
  DB_PASSWORD: "demo-password"
  API_KEY: "demo-api-key"
```

以上均為學習用假密碼。

正式環境不應直接將真實密碼提交至 Git。

本情境得分：30 / 30

<a id="s6"></a>

## 情境 C：Deployment 整合（35 分）

### C-1. 使用 envFrom（20 分）

**需求：**

| 項目 | 需求 |
|-----------------|----------------|
| Deployment Name | fastapi |
| Namespace | rag |
| Replicas | 3 |
| Selector | app: fastapi |
| Pod Label | app: fastapi |
| Container Name | fastapi |
| Image | rag-fastapi:v1 |
| Container Port | 8000 |
| ConfigMap | rag-config |
| Secret | rag-secret |

**要求：**

使用 envFrom， 將 rag-config 與 rag-secret 全部注入 Container。

**完整正確 YAML：**

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: fastapi
  namespace: rag
spec:
  replicas: 3
  selector:
    matchLabels:
      app: fastapi
  template:
    metadata:
      labels:
        app: fastapi
    spec:
      containers:
        - name: fastapi
          image: rag-fastapi:v1
          ports:
            - containerPort: 8000
          envFrom:
            - configMapRef:
                name: rag-config
            - secretRef:
                name: rag-secret
```

**部署後，每個 FastAPI Container 都會取得：**

```text
EMBEDDING_URL=http://embedding-service:8080
VLLM_URL=http://vllm-service:8000
DB_HOST=postgres-service
DB_PORT=5432
LOG_LEVEL=INFO
MAX_TOKENS=4096
DB_USERNAME=rag_user
DB_PASSWORD=demo-password
API_KEY=demo-api-key
```

**運作關係：**

```text
ConfigMap：rag-config
    │
    ├──────────┐
    │
         │ Secret：rag-secret
    │
         │
    └──────────┤
               ↓
         Pod Template
            envFrom
               ↓
           Deployment
               ↓
          ReplicaSet
               │        ┌───────┼───────┐        ↓
      ↓
      ↓
     Pod 1
```

Pod 2

```text
Pod 3        ↓
      ↓
      ↓
     Container 環境變數
```

**更精確的運作方式：**

1. Deployment 定義 Pod Template。
2. Deployment Controller 管理 ReplicaSet。
3. ReplicaSet Controller 建立 Pod。
4. Scheduler 選擇 Node。
5. Kubelet 根據 Pod 規格取得 ConfigMap 與 Secret。
6. Kubelet 在啟動 Container 時注入環境變數。
7. Python 程式讀取環境變數。

**注意：**

不是 Deployment Controller 直接將設定寫入 Container。

Deployment 負責定義引用關係， Kubelet 負責在 Container 啟動時取得及注入資料。

### C-2. 使用 env（15 分）

假設 Background Worker 只需要以下三個環境變數。

| 環境變數名稱 | 資料來源 | Key |
|-------------------|------------|-------------|
| DB_HOST | rag-config | DB_HOST |
| POSTGRES_PASSWORD | rag-secret | DB_PASSWORD |
| LOG_LEVEL | rag-config | LOG_LEVEL |

**完整正確 env 區塊：**

```yaml
env:
  - name: DB_HOST
    valueFrom:
      configMapKeyRef:
        name: rag-config
        key: DB_HOST
  - name: POSTGRES_PASSWORD
    valueFrom:
      secretKeyRef:
        name: rag-secret
        key: DB_PASSWORD
  - name: LOG_LEVEL
    valueFrom:
      configMapKeyRef:
        name: rag-config
        key: LOG_LEVEL
```

**注意：**

**Secret 中原本的 Key：**

DB_PASSWORD

**Container 環境變數名稱：**

POSTGRES_PASSWORD

兩者可以不相同。

**欄位解釋：**

| 欄位 | 意義 |
|----------------------|--------------------------|
| env[].name | Container 環境變數名稱 |
| configMapKeyRef.name | ConfigMap 資源名稱 |
| configMapKeyRef.key | ConfigMap 裡面的資料 Key |
| secretKeyRef.name | Secret 資源名稱 |
| secretKeyRef.key | Secret 裡面的資料 Key |

**範例：**

**Secret：**

```yaml
metadata:
  name: rag-secret
stringData:
  DB_PASSWORD: "demo-password"
```

**Deployment：**

```yaml
env:
  - name: POSTGRES_PASSWORD
    valueFrom:
      secretKeyRef:
        name: rag-secret
        key: DB_PASSWORD
```

**Container 中的環境變數：**

```text
POSTGRES_PASSWORD=demo-password
```

**Python 取得方式：**

```python
import os
password = os.getenv("POSTGRES_PASSWORD")
```

**不是使用：**

```python
os.getenv("DB_PASSWORD")
```

因為注入 Container 後， 環境變數名稱已經被指定為 POSTGRES_PASSWORD。

本情境得分：35 / 35

<a id="s7"></a>

## 四、env 與 envFrom 的差異

### 1. envFrom：全部匯入

```yaml
envFrom:
  - configMapRef:
      name: rag-config
  - secretRef:
      name: rag-secret
```

**適合：**

需要某份 ConfigMap 或 Secret 的所有設定。

**例如：**

**ConfigMap：**

```yaml
data:
  DB_HOST: "postgres-service"
  DB_PORT: "5432"
  LOG_LEVEL: "INFO"
```

**使用 envFrom：**

```yaml
envFrom:
  - configMapRef:
      name: rag-config
```

Container 就會取得以上三個環境變數。

### 2. env：指定匯入

```yaml
env:
  - name: DATABASE_HOST
    valueFrom:
      configMapKeyRef:
        name: rag-config
        key: DB_HOST
```

**適合：**

只需要指定的設定， 或者需要自訂環境變數名稱。

### 3. env 也可以直接指定 Value

```yaml
env:
  - name: LOG_LEVEL
    value: "INFO"
```

這種方式不需要 ConfigMap 或 Secret。

適合簡單且不敏感的固定設定。

但若設定需要獨立管理， 則可以使用 ConfigMap。

### 4. 比較表

| 功能 | envFrom | env |
|--------------------------|---------|-----|
| 一次匯入全部設定 | 可以 | 否 |
| 只匯入指定 Key | 否 | 可以|
| 自訂個別環境變數名稱 | 否 | 可以|
| 統一增加環境變數前綴 | 可以 | 可逐一設定 |
| 直接指定 Value | 否 | 可以|
| YAML 撰寫長度 | 較短 | 較長|
| 精確控制敏感資訊注入範圍 | 較弱 | 較佳|

**注意：**

env 與 envFrom 可以同時存在於同一個 Container。

**例如：**

```yaml
envFrom:
  - configMapRef:
      name: rag-config
env:
  - name: DB_PASSWORD
    valueFrom:
      secretKeyRef:
        name: rag-secret
        key: DB_PASSWORD
```

這樣可以匯入全部一般設定， 但只匯入需要的敏感資訊。

<a id="s8"></a>

## 五、Python 如何取得 Kubernetes 環境變數？

Kubernetes 只負責將設定注入 Container。

Python 程式仍然需要主動讀取環境變數。

**例如：**

```python
import os
EMBEDDING_URL = os.getenv("EMBEDDING_URL")
VLLM_URL = os.getenv("VLLM_URL")
DB_HOST = os.getenv("DB_HOST")
DB_PASSWORD = os.getenv("DB_PASSWORD")
DB_PORT = int(os.getenv("DB_PORT", "5432"))
MAX_TOKENS = int(os.getenv("MAX_TOKENS", "4096"))
LOG_LEVEL = os.getenv("LOG_LEVEL", "INFO")
```

**os.getenv 的基本語法：**

```python
os.getenv("環境變數名稱", "預設值")
```

**例如：**

```python
LOG_LEVEL = os.getenv("LOG_LEVEL", "INFO")
```

**代表：**

如果有 LOG_LEVEL 環境變數， 就使用該環境變數的值。

如果沒有， 則使用預設值 INFO。

**注意：**

環境變數本質上是字串。

因此數字需要自行轉換。

**例如：**

```python
DB_PORT = int(os.getenv("DB_PORT", "5432"))
```

<a id="s9"></a>

## 情境 D：設定更新與 kubectl（20 分）

假設 FastAPI Deployment 已經有三個正常運作的 Pod， 並透過 envFrom 讀取 ConfigMap。

**原本的 ConfigMap：**

```yaml
data:
  LOG_LEVEL: "INFO"
```

**現在修改為：**

```yaml
data:
  LOG_LEVEL: "DEBUG"
```

**執行：**

```bash
kubectl apply -f configmap.yaml
```

### D-1. 設定更新觀念（10 分）

**Q1：已經運作中的三個 Pod， 其環境變數會立即變成 DEBUG 嗎？**

**答案：** 不會。

透過 env 或 envFrom 注入的環境變數， 是在 Container 啟動時取得。

執行中的 Container 不會因為 ConfigMap 更新， 就自動修改原本的環境變數。

需要重新啟動 Container 或重新建立 Pod， 才能取得新的設定。

實務上通常使用 rollout restart， 讓 Deployment 重新建立 Pod。

**Q2：只修改 ConfigMap， 是否會自動觸發 Deployment Rolling Update？**

**答案：** 不會。

ConfigMap 與 Deployment 是兩個獨立資源。

Deployment 只引用 ConfigMap 的名稱， 而不是將 ConfigMap 的所有資料直接寫入 Pod Template。

**例如：**

```yaml
envFrom:
  - configMapRef:
      name: rag-config
```

即使 rag-config 裡面的 LOG_LEVEL 發生變化， Deployment 的 spec.template 仍然沒有改變。

因此不會自動觸發 Deployment Rollout。

**Q3：如果想讓所有 Pod 取得新的環境變數， 需要重新 Build Docker Image 嗎？**

**答案：** 不需要。

只需要讓 Deployment 重新建立 Pod。

新的 Container 就會取得最新的 ConfigMap 與 Secret。

**不需要：**

- 修改 Python 程式（假設程式已經讀取環境變數）。
- 重新 Build Docker Image。
- 重新 Push Image。
- 刪除並重新建立 Deployment 資源。

**Q4：如果想讓 Deployment 重新建立 Pod， 應該使用什麼 kubectl 指令？**

**答案：**

```bash
kubectl rollout restart deployment fastapi -n rag
```

**或者：**

```bash
kubectl rollout restart deployment/fastapi -n rag
```

### D-2. kubectl 操作（10 分）

1. 查看所有 ConfigMap。

```bash
kubectl get configmap -n rag
```

**簡寫：**

```bash
kubectl get cm -n rag
```

2. 查看 rag-config 的詳細資訊。

```bash
kubectl describe configmap rag-config -n rag
```

**簡寫：**

```bash
kubectl describe cm rag-config -n rag
```

3. 查看所有 Secret。

```bash
kubectl get secret -n rag
```

4. 重新部署 fastapi Deployment 所管理的 Pod。

```bash
kubectl rollout restart deployment fastapi -n rag
```

5. 在名稱為 fastapi-abc 的 Pod 中， 查看 LOG_LEVEL 環境變數。

```bash
kubectl exec fastapi-abc -n rag -- printenv LOG_LEVEL
```

**或者：**

```bash
kubectl exec pod/fastapi-abc -n rag -- printenv LOG_LEVEL
```

本情境最終得分：20 / 20

<a id="s10"></a>

## 額外問題 1：Base64 是編碼，它的用意是什麼？

**Q：Base64 是編碼，那它的用意是什麼？**

**答案：**

Base64 的主要用途是將任意二進位資料， 轉換成容易儲存及傳輸的文字格式。

而不是保護資料。

**電腦中的資料：**

- 文字
- 圖片
- PDF
- 憑證
- 私鑰
- 音訊
- 其他二進位資料

本質上都可以用 Bytes 表示。

但是 JSON 等資料格式需要使用適當的文字形式 來表示任意二進位資料。

因此 Base64 可以提供一種統一表示方式。

**例如：**

**原始文字：**

Hello

**二進位表示：**

01001000 01100101 01101100 01101100 01101111

**經過 Base64 編碼：**

SGVsbG8=

**再經過 Base64 解碼：**

Hello

**流程：**

```text
原始資料
    ↓
Base64 Encode
    ↓
可用文字表示的資料
    ↓
Base64 Decode
    ↓
原始資料
```

**Base64 使用的主要字元：**

ABCDEFGHIJKLMNOPQRSTUVWXYZ abcdefghijklmnopqrstuvwxyz 0123456789 +/

並可能使用 "=" 作為填補字元。

**補充：**

Base64 通常會讓資料大小增加約 33%， 它不是壓縮技術。

### 為什麼 Kubernetes Secret 使用 Base64？

Secret 不只可以儲存密碼， 還可以儲存各種二進位資料。

**例如：**

- TLS 憑證
- 私鑰
- Token
- 密碼
- 二進位檔案

Base64 可以將這些資料統一轉換成 適合 YAML、JSON 表示的文字。

**例如：**

**原始密碼：**

hello

**Base64：**

aGVsbG8=

**Secret 可以使用：**

```yaml
stringData:
  PASSWORD: "hello"
```

**或者：**

```yaml
data:
  PASSWORD: aGVsbG8=
```

兩種寫法儲存的原始資料相同。

當 Kubernetes 將 Secret 注入環境變數時， Container 取得的是原始值：

```text
PASSWORD=hello
```

**而不是：**

```text
PASSWORD=aGVsbG8=
```

因此 Python 不需要自行進行 Base64 解碼。

```python
import os
password = os.getenv("PASSWORD")
```

**取得結果：**

hello

### Base64 Encode / Decode 指令

**Linux：**

# Base64 編碼

printf '%s' 'hello' | base64

**結果：**

aGVsbG8=

# Base64 解碼

printf '%s' 'aGVsbG8=' | base64 -d

**結果：**

hello

**Python：**

```python
import base64
original = "hello"
encoded = base64.b64encode(original.encode()).decode()
decoded = base64.b64decode(encoded).decode()
print(encoded)
print(decoded)
```

**輸出：**

aGVsbG8= hello

### 編碼、加密、雜湊的差異

| 比較 | Encoding | Encryption | Hashing |
|--------------|----------|------------|---------|
| 中文 | 編碼 | 加密 | 雜湊 |
| 目的 | 格式轉換 | 資料保護 | 資料摘要|
| 能否還原 | 可以 | 可以* | 不設計還原 |
| 需要秘密金鑰 | 否 | 通常需要 | 不一定 |
| 範例 | Base64 | AES | SHA-256 |

* 需要適當的解密金鑰。

**Base64：**

hello → aGVsbG8= → hello

任何人取得編碼資料後， 都可以透過公開規則還原。

**Encryption：**

```text
原始資料
    ↓
使用加密金鑰 加密資料
    ↓
使用適當解密金鑰 原始資料
```

**Hashing：**

```text
原始資料
    ↓
固定長度摘要
```

雜湊函數設計上不提供逆向還原操作。

但如果原始資料容易猜測， 仍可能透過暴力猜測或字典攻擊找出原始值。

因此使用者登入密碼通常應採用 Argon2、 bcrypt 等適合密碼儲存的演算法， 而不是單純使用 Base64 或 SHA-256。

**注意專有名詞：**

Base64 是 Encode / Decode。

**中文應該使用：**

編碼 / 解碼

**而不是：**

加密 / 解密

<a id="s11"></a>

## 額外問題 2：為什麼修改 ConfigMap 不會觸發 Rollout？

假設有兩份 YAML。

**ConfigMap：**

```yaml
apiVersion: v1
kind: ConfigMap
metadata:
  name: rag-config
  namespace: rag
data:
  LOG_LEVEL: "INFO"
```

**Deployment：**

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: fastapi
  namespace: rag
spec:
  replicas: 3
  selector:
    matchLabels:
      app: fastapi
  template:
    metadata:
      labels:
        app: fastapi
    spec:
      containers:
        - name: fastapi
          image: rag-fastapi:v1
          envFrom:
            - configMapRef:
                name: rag-config
```

**現在只修改 ConfigMap：**

```yaml
data:
  LOG_LEVEL: "DEBUG"
```

**Deployment 的內容仍然是：**

```yaml
envFrom:
  - configMapRef:
      name: rag-config
```

**也就是說：**

ConfigMap 內容改變了。

但 Deployment 的 Pod Template 沒有改變。

Kubernetes Deployment 的 Rollout， 主要是由 spec.template 的變化觸發。

**因此：**

```text
修改 ConfigMap 內容
    ↓
Deployment spec.template 沒有改變
    ↓
不會自動觸發 Rollout
    ↓
既有 Container 繼續使用舊的環境變數
```

**重要觀念：**

引用某個 Kubernetes 資源， 不代表該資源的內容發生變化時， 引用者也一定會自動更新。

<a id="s12"></a>

## 額外問題 3：kubectl rollout restart 到底做了什麼？

**Q：之前學過只有修改 Pod Template 才會觸發 Rollout。**

為什麼執行 rollout restart， 即使沒有修改 Image，也可以觸發 Rolling Update？

**答案：**

```bash
kubectl rollout restart 會修改 Deployment 的 Pod Template Annotation。
```

**例如：**

```yaml
spec:
  template:
    metadata:
      annotations:
        kubectl.kubernetes.io/restartedAt: "2026-12-15T14:33:00+08:00"
```

以上時間為示意值。

**因為 Annotation 位於：**

spec.template.metadata.annotations

所以 Pod Template 發生變化。

**完整流程：**

```text
kubectl rollout restart deployment fastapi -n rag
    ↓
修改 Pod Template Annotation
    ↓
Deployment Controller 偵測 Pod Template 改變
    ↓
通常建立新的
ReplicaSet
    ↓
依 Deployment 更新策略替換舊
Pod
    ↓
新 Pod 建立
    ↓
Kubelet 啟動新的 Container
    ↓
讀取最新 ConfigMap 與 Secret
    ↓
LOG_LEVEL=DEBUG
```

**假設使用預設 RollingUpdate 策略：**

**更新前：**

```text
ReplicaSet V1
├── Pod 1：INFO
├── Pod 2：INFO
└── Pod 3：INFO
```

**更新完成後：**

```text
ReplicaSet V1
└── 0 Pods
```

```text
ReplicaSet V2
├── Pod 4：DEBUG
├── Pod 5：DEBUG
└── Pod 6：DEBUG
```

**注意：**

ReplicaSet 版本更新， 不代表 Container Image 一定更新。

因為 Kubernetes 是根據整個 Pod Template 判斷部署版本是否發生變化， 而不是只根據 Image Tag。

<a id="s13"></a>

## 額外問題 4：修改 ConfigMap 後增加 replicas 會怎樣？

**假設原本有三個 FastAPI Pod：**

Pod 1：LOG_LEVEL=INFO Pod 2：LOG_LEVEL=INFO Pod 3：LOG_LEVEL=INFO

**現在修改 ConfigMap：**

```yaml
data:
  LOG_LEVEL: "DEBUG"
```

沒有執行 rollout restart。

**只將 Deployment 的 replicas：**

```yaml
replicas: 3
```

**修改成：**

```yaml
replicas: 5
```

假設原本三個 Container 持續執行且沒有重啟， 新的 ConfigMap 已可供 Kubelet 取得。

**結果：**

| Pod | LOG_LEVEL |
|----------------|-----------|
| Pod 1 | INFO |
| Pod 2 | INFO |
| Pod 3 | INFO |
| Pod 4（新建立）| DEBUG |
| Pod 5（新建立）| DEBUG |

**原因：**

原本的 Container 已經取得環境變數， 不會自動修改。

新建立的 Container 則會讀取最新設定。

因此同一個 Deployment 之下， 有可能同時存在不同設定值的 Pod。

這也是修改 ConfigMap 後， 通常需要執行 rollout restart 的原因。

<a id="s14"></a>

## 額外問題 5：哪些操作會觸發 Deployment Rollout？

| 修改內容 | 自動觸發 Rollout |
|--------------------------------|------------------|
| ConfigMap data | 否 |
| Secret data | 否 |
| Deployment metadata.labels | 否 |
| Deployment metadata.annotations| 否 |
| spec.replicas | 否 |
| spec.template.metadata.labels | 是* |
| spec.template 的 annotations | 是 |
| Container Image | 是 |
| Container env | 是 |
| Container envFrom | 是 |
| Container resources | 是 |
| kubectl rollout restart | 是 |

* 修改後仍須符合 Deployment Selector。

**核心規則：**

只有合法且實際改變 Deployment 的 spec.template， 才會因 Pod Template 更新而觸發新的 Rollout。

**例如：**

**修改 ConfigMap 內容：**

```yaml
data:
  LOG_LEVEL: "DEBUG"
```

不會自動觸發。

**但是修改 Deployment 引用的 ConfigMap 名稱：**

```yaml
envFrom:
  - configMapRef:
      name: rag-config-v2
```

則會觸發。

因為這次 Deployment 的 Pod Template 真的發生了變化。

<a id="s15"></a>

## 額外問題 6：Secret 更新後也需要重新部署嗎？

**答案：** 如果透過環境變數注入，通常需要。

**例如：**

**原本：**

```yaml
stringData:
  DB_PASSWORD: "old-password"
```

**修改：**

```yaml
stringData:
  DB_PASSWORD: "new-password"
```

**執行：**

```bash
kubectl apply -f secret.yaml
```

既有 Container 的 DB_PASSWORD 仍然可能是 old-password。

**需要執行：**

```bash
kubectl rollout restart deployment fastapi -n rag
```

新 Container 才會讀取新的密碼。

**注意：**

修改 Kubernetes Secret， 不代表 PostgreSQL 資料庫本身的密碼也會自動修改。

**如果要進行資料庫密碼輪替， 需要協調：**

1. PostgreSQL 實際帳號密碼。
2. Kubernetes Secret。
3. FastAPI 等應用程式的連線設定。
4. 應用程式重新連線及部署流程。

否則可能導致新舊密碼不一致， 造成服務中斷。

<a id="s16"></a>

## 額外問題 7：使用 Volume 掛載時也需要重新部署嗎？

**ConfigMap 與 Secret 有兩種主要使用方式：**

1. 環境變數。
2. Volume 掛載成檔案。

| 使用方式 | 既有 Container 是否自動取得更新 |
|----------------|--------------------------------|
| env | 否 |
| envFrom | 否 |
| 一般 Volume 掛載| 通常會逐步更新檔案內容 |
| subPath 掛載 | 不會自動更新掛載的設定檔案 |

**如果使用環境變數：**

```text
ConfigMap 更新
    ↓
既有環境變數不變
    ↓
需要重新啟動 Container 或重新建立 Pod
```

**如果使用一般 Volume：**

```text
ConfigMap 更新
    ↓
Kubelet 在一段時間後更新掛載檔案
    ↓
應用程式重新讀取檔案
    ↓
新設定生效
```

**注意：**

檔案更新， 不代表應用程式一定會自動重新讀取設定。

例如 Python 程式只在啟動時讀取設定檔， 即使檔案已經更新， 程式仍然可能使用舊設定。

**因此需要應用程式支援：**

- Hot Reload
- 重新讀取設定檔
- 檔案變化監控

或者重新啟動應用程式。

Volume、VolumeMount、subPath 等詳細 YAML， 會在第 7 題 Storage 與 StatefulSet 繼續學習。

<a id="s17"></a>

## 額外問題 8：kubectl exec 的指令格式

**我原本的錯誤寫法：**

```bash
kubectl exec pod fastapi-abc -n rag -- printenv LOG_LEVEL
```

**正確寫法：**

```bash
kubectl exec fastapi-abc -n rag -- printenv LOG_LEVEL
```

**或者：**

```bash
kubectl exec pod/fastapi-abc -n rag -- printenv LOG_LEVEL
```

**原因：**

```bash
kubectl exec 接受 Pod 名稱， 或 TYPE/NAME 格式。
```

不能直接按照 kubectl get 的方式， 將 pod 和 Pod Name 分成兩個位置參數。

**比較：**

```bash
kubectl get pod fastapi-abc -n rag
kubectl describe pod fastapi-abc -n rag
kubectl delete pod fastapi-abc -n rag
kubectl exec fastapi-abc -n rag -- printenv LOG_LEVEL
kubectl exec pod/fastapi-abc -n rag -- printenv LOG_LEVEL
```

### "--" 是什麼意思？

**例如：**

```bash
kubectl exec fastapi-abc -n rag -- printenv LOG_LEVEL
```

**"--" 前面：**

```bash
kubectl exec fastapi-abc -n rag
```

代表 Kubernetes 操作及參數。

**"--" 後面：**

printenv LOG_LEVEL

代表要在 Container 裡面執行的指令。

**整體意思：**

在 rag Namespace 中， 找到 fastapi-abc Pod， 並在 Container 裡面執行：

printenv LOG_LEVEL

### 其他 kubectl exec 範例

**查看 DB_HOST：**

```bash
kubectl exec fastapi-abc -n rag -- printenv DB_HOST
```

**查看 MAX_TOKENS：**

```bash
kubectl exec fastapi-abc -n rag -- printenv MAX_TOKENS
```

**進入 Container Shell：**

```bash
kubectl exec -it fastapi-abc -n rag -- /bin/sh
```

**如果 Container 有 Bash：**

```bash
kubectl exec -it fastapi-abc -n rag -- /bin/bash
```

**如果 Pod 有多個 Container：**

```bash
kubectl exec fastapi-abc -n rag -c fastapi -- printenv LOG_LEVEL
```

**注意：**

printenv、sh、bash 等指令， 必須存在於 Container Image 中。

此外，正式環境應避免輸出完整環境變數， 因為其中可能包含 Secret、API Key 或資料庫密碼。

<a id="s18"></a>

## 額外問題 9：kubectl rollout restart 的指令格式

**我原本的錯誤寫法：**

```bash
kubectl rollout restart -n rag
```

**問題：**

沒有指定要重新部署的資源。

**另一個錯誤寫法：**

```bash
kubectl rollout restart fastapi -n rag
```

**問題：**

fastapi 是 Deployment 名稱， 不是 Resource Type。

**正確寫法：**

```bash
kubectl rollout restart deployment fastapi -n rag
```

**或者：**

```bash
kubectl rollout restart deployment/fastapi -n rag
```

**查看更新進度：**

```bash
kubectl rollout status deployment/fastapi -n rag
```

**查看更新歷史：**

```bash
kubectl rollout history deployment/fastapi -n rag
```

**查看 ReplicaSet：**

```bash
kubectl get rs -n rag
```

**查看 Pod：**

```bash
kubectl get pods -n rag -w
```

**確認新設定：**

```bash
kubectl exec <new-pod-name> -n rag -- printenv LOG_LEVEL
```

**預期結果：**

DEBUG

**注意：**

rollout restart 並不是單純將原本的 Pod 關閉再打開。

對 Deployment 而言， 它會透過 Pod Template 更新觸發重新部署。

原本的 Pod 通常會被新的 Pod 取代。

<a id="s19"></a>

## 額外問題 10：Docker Compose 與 Kubernetes 設定管理的關係

**Docker Compose 常使用：**

.env env_file environment Docker Secrets Volume

**Kubernetes 則常使用：**

ConfigMap Secret env envFrom Volume

**用途比較：**

| 需求 | Docker Compose | Kubernetes |
|--------------------|----------------|------------|
| 管理一般設定 | .env 等 | ConfigMap |
| 管理敏感資訊 | Docker Secrets | Secret |
| 匯入環境變數檔案 | env_file | envFrom* |
| 指定個別環境變數 | environment | env |
| 掛載設定檔案 | Volume | Volume |

* envFrom 引用 ConfigMap 或 Secret，

不是直接讀取本機 .env 檔案。

**注意：**

Docker Compose 的 .env 預設主要用於變數替換， 不代表所有 .env 變數會自動注入 Container。

需要透過 environment 或 env_file 等設定。

**例如：**

**.env：**

```text
DB_HOST=postgres-service
DB_PORT=5432
```

**可以建立 Kubernetes ConfigMap：**

```bash
kubectl create configmap rag-config \
```

--from-env-file=.env \

-n rag

如果 .env 裡面包含敏感資訊， 則不應直接將整份檔案建立成 ConfigMap。

應將一般設定與敏感資訊分開管理。

<a id="s20"></a>

## 六、完整 kubectl 指令整理

```bash
# 查看所有 ConfigMap
kubectl get configmap -n rag

# 簡寫
kubectl get cm -n rag

# 查看 ConfigMap 詳細資訊
kubectl describe cm rag-config -n rag

# 查看 ConfigMap 完整 YAML
kubectl get cm rag-config -n rag -o yaml

# 查看所有 Secret
kubectl get secret -n rag

# 查看 Secret 基本資訊
kubectl describe secret rag-secret -n rag

# 套用 ConfigMap
kubectl apply -f configmap.yaml

# 套用 Secret
kubectl apply -f secret.yaml

# 套用 Deployment
kubectl apply -f deployment.yaml

# 重新部署 FastAPI
kubectl rollout restart deployment/fastapi -n rag

# 查看重新部署進度
kubectl rollout status deployment/fastapi -n rag

# 查看 Deployment 歷史版本
kubectl rollout history deployment/fastapi -n rag

# 查看所有 ReplicaSet
kubectl get rs -n rag

# 查看所有 Pod
kubectl get pods -n rag

# 持續觀察 Pod 狀態
kubectl get pods -n rag -w

# 查看 Pod 環境變數
kubectl exec fastapi-abc -n rag -- printenv LOG_LEVEL

# 查看特定 Container 的環境變數
kubectl exec fastapi-abc -n rag -c fastapi -- printenv LOG_LEVEL

# 從本機環境變數檔案建立 ConfigMap
kubectl create configmap rag-config --from-env-file=config.env -n rag

# 從本機敏感設定檔案建立 Secret
kubectl create secret generic rag-secret --from-env-file=secret.env -n rag

# 刪除 ConfigMap
kubectl delete configmap rag-config -n rag

# 刪除 Secret
kubectl delete secret rag-secret -n rag
```

**注意：**

刪除仍被應用程式引用的 ConfigMap 或 Secret， 可能導致之後新建立的 Container 無法正常啟動。

上述刪除指令應只在確認影響範圍後使用。

<a id="s21"></a>

## 七、完整整合部署 YAML

假設 rag Namespace 已經存在。

可以將 ConfigMap、Secret、Deployment 與 Service 放在同一個 YAML 檔案。

不同資源之間使用 "---" 分隔。

```yaml
apiVersion: v1
kind: ConfigMap
metadata:
  name: rag-config
  namespace: rag
data:
  EMBEDDING_URL: "http://embedding-service:8080"
  VLLM_URL: "http://vllm-service:8000"
  DB_HOST: "postgres-service"
  DB_PORT: "5432"
  LOG_LEVEL: "INFO"
  MAX_TOKENS: "4096"
---
apiVersion: v1
kind: Secret
metadata:
  name: rag-secret
  namespace: rag
type: Opaque
stringData:
  DB_USERNAME: "rag_user"
  DB_PASSWORD: "demo-password"
  API_KEY: "demo-api-key"
---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: fastapi
  namespace: rag
spec:
  replicas: 3
  selector:
    matchLabels:
      app: fastapi
  template:
    metadata:
      labels:
        app: fastapi
    spec:
      containers:
        - name: fastapi
          image: rag-fastapi:v1
          ports:
            - containerPort: 8000
          envFrom:
            - configMapRef:
                name: rag-config
            - secretRef:
                name: rag-secret
---
apiVersion: v1
kind: Service
metadata:
  name: fastapi-service
  namespace: rag
spec:
  type: ClusterIP
  selector:
    app: fastapi
  ports:
    - port: 80
      targetPort: 8000
      protocol: TCP
```

**假設儲存成：**

rag-fastapi.yaml

**建立 Namespace（如果尚未存在）：**

```bash
kubectl create namespace rag
```

**部署：**

```bash
kubectl apply -f rag-fastapi.yaml
```

**查看 Deployment：**

```bash
kubectl get deployment -n rag
```

**查看 Pod：**

```bash
kubectl get pods -n rag
```

**查看 Service：**

```bash
kubectl get svc -n rag
```

**查看 ConfigMap：**

```bash
kubectl get cm -n rag
```

**查看 Secret：**

```bash
kubectl get secret -n rag
```

**查看部署狀態：**

```bash
kubectl rollout status deployment/fastapi -n rag
```

**從本機測試 FastAPI：**

```bash
kubectl port-forward -n rag svc/fastapi-service 8080:80
```

**存取網址：**

```text
http://localhost:8080
```

**注意：**

以上是整合 YAML 練習。

**真正部署成功還需要：**

- Kubernetes Cluster 正常運作。
- rag-fastapi:v1 Image 已經存在且可以拉取。
- FastAPI 程式能夠讀取環境變數。
- FastAPI 實際監聽適當的網路介面與 8000 Port。
- 相關 Embedding、vLLM、PostgreSQL 服務已部署。
- Secret 內容與實際服務認證設定一致。

目前尚未執行實際 Cluster 驗證。

<a id="s22"></a>

## 八、本題曾經犯過的錯誤

### 錯誤 1：沒有直接回答 ConfigMap 是否會觸發 Rollout

**原本回答：**

spec.template 底下修改都會 Rolling Update。

這個觀念方向正確， 但 ConfigMap 本身不是 Deployment 的 spec.template。

**正確觀念：**

只修改 ConfigMap， 不會自動觸發 Deployment Rollout。

### 錯誤 2：rollout restart 缺少資源類型

**錯誤：**

```bash
kubectl rollout restart -n rag
kubectl rollout restart fastapi -n rag
```

**正確：**

```bash
kubectl rollout restart deployment fastapi -n rag
```

### 錯誤 3：kubectl exec 指令格式

**錯誤：**

```bash
kubectl exec pod fastapi-abc -n rag -- printenv LOG_LEVEL
```

**正確：**

```bash
kubectl exec fastapi-abc -n rag -- printenv LOG_LEVEL
```

**或者：**

```bash
kubectl exec pod/fastapi-abc -n rag -- printenv LOG_LEVEL
```

### 錯誤 4：Base64 專有名詞

**原本回答：**

沒有被加密，因為大家都能解密。

**較精確的說法：**

沒有被加密。

因為 Base64 是編碼， 任何取得編碼資料的人都可以解碼。

不是解密。

### 補充：YAML 縮排及多資源分隔

YAML 縮排應使用空格，而不是 Tab。

如果多份 Kubernetes 資源放在同一個 YAML 檔案， 必須使用 "---" 分隔。

<a id="s23"></a>

## 九、RAG 系統中的元件整合

```text
公司使用者
    ↓
Frontend
Service
    ↓
Frontend
Pod
    ↓
FastAPI
Service
    ↓
FastAPI Pod
    │
    ├── ConfigMap
    │   ├── EMBEDDING_URL
    │   ├── VLLM_URL
    │   ├── DB_HOST
    │   ├── DB_PORT
    │   └── LOG_LEVEL
    │
    ├── Secret
    │   ├── DB_USERNAME
    │   ├── DB_PASSWORD
    │   └── API_KEY
    │
    ├── Embedding Service
    │       ↓
    │   Embedding Pods
    │
    ├── vLLM Service
    │       ↓
    │   GPU Inference Pods
    │
    └── PostgreSQL Service
            ↓
        PostgreSQL Pod
```

**注意：**

ConfigMap 與 Secret 並不是 HTTP 服務。

上圖的 ConfigMap 與 Secret， 表示 FastAPI 的設定來源關係， 不是 HTTP Request 流量路徑。

FastAPI 透過環境變數取得服務網址及認證設定， 再透過 Service 呼叫其他應用程式。

<a id="s24"></a>

## 十、本題核心觀念總整理

1. ConfigMap 用於管理一般設定。
2. Secret 用於管理敏感資訊。
3. 兩者都可以將應用程式與部署設定分離。
4. 同一個 Docker Image 可以搭配不同環境的設定。
5. ConfigMap 的 data 必須使用字串。
6. ConfigMap 不需要 spec、replicas 或 selector。
7. Secret 的 type: Opaque 代表一般用途。
8. Secret 的 stringData 可以直接填入原始字串。
9. Secret 的 data 使用 Base64 編碼資料。
10. Base64 是編碼，不是加密。
11. Base64 的主要用途是將任意二進位資料 表示成容易儲存及傳輸的文字。
12. Kubernetes 會處理 Secret 的編碼及解碼， 應用程式不需要自行解碼注入的環境變數。
13. Secret 預設不保證靜態資料加密。
14. 正式環境需要額外配置 Secret 安全管理機制。
15. envFrom 可以一次匯入全部設定。
16. env 可以指定匯入個別 Key。
17. env 可以自訂 Container 環境變數名稱。
18. env 也可以直接使用 value 指定設定。
19. env 與 envFrom 可以同時使用。
20. ConfigMap、Secret 與引用它們的 Pod 通常需要位於相同 Namespace。
21. Kubelet 在 Container 啟動時取得並注入環境變數。
22. Python 可以透過 os.getenv() 取得環境變數。
23. 環境變數是字串，數字需要自行轉換。
24. 修改 ConfigMap 不會自動更新既有環境變數。
25. 修改 Secret 不會自動更新既有環境變數。
26. 修改 ConfigMap 或 Secret 不會自動觸發 Rollout。
27. Deployment 只引用 ConfigMap 或 Secret 的名稱， 不代表其內容會直接成為 Pod Template 的一部分。
28. kubectl rollout restart 會修改 Pod Template Annotation。
29. 因為 Pod Template 發生變化， 所以 rollout restart 可以觸發重新部署。
30. 更新設定不需要重新 Build Docker Image， 前提是應用程式已支援從外部讀取設定。
31. 新建立的 Container 可以取得最新 ConfigMap 與 Secret。
32. 修改 ConfigMap 後只增加 replicas， 可能導致新舊 Pod 使用不同設定值。
33. 透過一般 Volume 掛載的 ConfigMap 與 Secret， 檔案內容通常可以逐步更新。
34. 應用程式必須重新讀取檔案， 才能實際使用新設定。
35. subPath 掛載的 ConfigMap 或 Secret 檔案， 不會自動取得設定更新。
36. kubectl exec 可以在 Container 裡面執行指令。
37. kubectl exec 的 "--" 用於分隔 kubectl 參數 與 Container 內部指令。
38. kubectl rollout restart 必須指定操作資源。
39. Kubernetes Secret 更新， 不代表外部資料庫密碼會同步修改。
40. YAML 縮排應使用空格， 多份資源可透過 "---" 分隔。

<a id="s25"></a>

## 十一、目前已學會的 Kubernetes 元件分工

| 元件 | 主要責任 |
|---------------|--------------------------|
| Pod | 實際執行應用程式 |
| Deployment | 管理部署及版本 |
| ReplicaSet | 維持 Pod 副本數 |
| Scheduler | 選擇 Pod 部署的 Node |
| Kubelet | 管理 Node 上的 Pod |
| Service | 提供穩定服務入口 |
| EndpointSlice | 記錄服務後端資訊 |
| CoreDNS | Kubernetes DNS 解析 |
| ConfigMap | 管理一般設定 |
| Secret | 管理敏感資訊 |
| envFrom | 批次注入環境變數 |
| env | 指定個別環境變數 |

**簡單記憶：**

Deployment： 如何部署應用程式。

Service： 如何穩定找到應用程式。

ConfigMap： 如何提供一般設定。

Secret： 如何提供敏感設定。

Pod： 實際執行應用程式。

<a id="s26"></a>

## 十二、課程進度

第一階段：基礎元件理解

10 / 10 題，已完成。

第二階段：YAML 與 kubectl

| 題目 | 主題 | 狀態 |
|------|--------------------------|--------------|
| 1 | YAML 基本結構 | 已完成 |
| 2 | Pod YAML 撰寫 | 已完成 |
| 3 | Deployment YAML 撰寫 | 已完成 |
| 4 | Labels 與 Selector | 已完成（99分） |
| 5 | Service YAML 撰寫 | 已完成（100分）|
| 6 | ConfigMap 與 Secret | 已完成（100分）|
| 7 | Storage 與 StatefulSet | 下一題 |
| 8 | Job、CronJob、DaemonSet | 尚未完成 |
| 9 | Probe 與部署更新機制 | 尚未完成 |
| 10 | 完整 FastAPI 部署實戰 | 尚未完成 |

目前進度：6 / 10

完成比例：60%

第 6 題最終得分：100 / 100

本題學習狀態：已通過。

**備註：**

目前為觀念、手寫 YAML 及 kubectl 指令驗收， 尚未在實際 Kubernetes Cluster 執行部署驗證。

**下一題：**

第 7 題：Storage 與 StatefulSet

**預計學習：**

- Volume
- VolumeMount
- emptyDir
- hostPath
- ConfigMap Volume
- Secret Volume
- PersistentVolume（PV）
- PersistentVolumeClaim（PVC）
- StorageClass
- StatefulSet
- volumeClaimTemplates
- Headless Service
- PostgreSQL 資料持久化
- Pod 刪除重建後的資料保留

**教學規則：**

批改及整理完成後先停止。

等我主動說「下一題」， 才開始下一個主題，不要自動出題。
