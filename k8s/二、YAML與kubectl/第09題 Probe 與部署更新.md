# 第二階段｜第 9 題：Probe 與部署更新機制

> **第一次得分：** 88 / 100???**第二次得分：** ???**學習狀態：** 已通過

<details>
<summary>章節導覽</summary>

- [一、為什麼需要 Probe？](#s1)
- [二、Probe 的執行順序](#s2)
- [三、Running 與 Ready 的差異](#s3)
- [四、readinessProbe 與 Service 的關係](#s4)
- [五、Probe 的檢查方式](#s5)
- [六、FastAPI 如何提供健康檢查 API？](#s6)
- [七、Probe 的重要參數](#s7)
- [八、startupProbe 的啟動容許時間](#s8)
- [額外問題 1：startupProbe 是什麼層級？](#s9)
- [情境 A：Probe 觀念判斷（20 分）](#s10)
- [九、RollingUpdate 與 Recreate](#s11)
- [十、maxSurge 與 maxUnavailable](#s12)
- [情境 B：FastAPI Probe 與 Deployment YAML（30 分）](#s13)
- [情境 C：RollingUpdate 與 GPU 資源判斷（25 分）](#s14)
- [十一、GPU 不足與模型未載入完成的差異](#s15)
- [十二、Rollback 與 Deployment 歷史版本](#s16)
- [十三、Rollback 可以還原哪些內容？](#s17)
- [情境 D：故障排查（15 分）](#s18)
- [額外問題 2：PostgreSQL 掛掉，為什麼不使用 livenessProbe？](#s19)
- [額外問題 3：Rollback 為什麼不會還原 ConfigMap？](#s20)
- [額外問題 4：如何同時還原 Image 與 ConfigMap？](#s21)
- [情境 E：kubectl 操作（10 分）](#s22)
- [額外問題 5：kubectl get pods 與 -o wide 的差異](#s23)
- [額外問題 6：kubectl set image 如何指定 Container？](#s24)
- [額外問題 7：PVC 檔案怎麼還原？ PVC 如何建立不同資料版本？](#s25)
- [額外問題 8：Backup 如何保存 PVC 的歷史資料？](#s26)
- [額外問題 9：VolumeSnapshot 是什麼？](#s27)
- [額外問題 10：如何建立 VolumeSnapshot YAML？](#s28)
- [額外問題 11：如何從 VolumeSnapshot 還原 PVC？](#s29)
- [額外問題 12：應用程式如何自行建立檔案版本？](#s30)
- [額外問題 13：PostgreSQL 的資料如何還原？](#s31)
- [額外問題 14：PostgreSQL PITR 是什麼？](#s32)
- [額外問題 15：Persistence、Replication、Backup、Versioning](#s33)
- [額外問題 16：各種資源的版本如何建立與還原？](#s34)
- [十四、本題曾經犯過的錯誤](#s35)
- [十五、針對性補考題目與正確答案](#s36)
- [十六、完整 kubectl 指令整理](#s37)
- [十七、故障排查流程](#s38)
- [十八、未來實際 Cluster 驗證流程](#s39)
- [十九、RAG 系統的 Probe 設計方向](#s40)
- [二十、RAG 系統整合架構](#s41)
- [二十一、本題核心觀念總整理](#s42)
- [二十二、最簡單的生活化記憶表](#s43)
- [二十三、最終評分](#s44)
- [二十四、課程進度](#s45)

</details>

<a id="s1"></a>

## 一、為什麼需要 Probe？

假設 vLLM Container 已經啟動， 但是大型語言模型需要五分鐘才能載入完成。

**此時：**

Container：Running

模型：尚未載入完成

使用者：無法正常使用推論服務

Kubernetes 知道 Container 已經開始執行， 但不一定知道應用程式是否真的可以提供服務。

因此需要 Probe（健康探測）。

**Probe 可以協助 Kubernetes 判斷：**

- 應用程式是否完成啟動。
- 應用程式是否正常存活。
- 應用程式是否可以接收流量。

### 三種 Probe 小學生版理解

**startupProbe：**

你起床了嗎？

確認應用程式是否完成啟動。

如果超過允許的啟動時間仍然失敗， 就終止 Container，並依重啟策略處理。

**livenessProbe：**

你還活著嗎？

確認應用程式是否正常運作。

例如 Python 程式卡死， 需要重新啟動 Container。

**readinessProbe：**

你可以開始接客人了嗎？

確認應用程式是否可以正常提供服務。

如果暫時不能提供服務， 就停止將一般 Service 新流量分配給它。

不需要因此重新啟動 Container。

### 三種 Probe 比較

| Probe | 檢查目的 | 達到失敗門檻後 |
|----------------|------------------|----------------------------|
| startupProbe | 是否完成啟動 | 終止 Container，依策略重啟 |
| livenessProbe | 是否正常存活 | 終止 Container，依策略重啟 |
| readinessProbe | 是否可以提供服務 | Pod Not Ready |

**Deployment 的 Pod 使用：**

```yaml
restartPolicy: Always
```

因此 startupProbe 或 livenessProbe 達到失敗門檻後，通常會重新啟動 Container。

readinessProbe 失敗不會直接重啟 Container。

<a id="s2"></a>

## 二、Probe 的執行順序

假設同時設定三種 Probe。

```text
Container 啟動
↓ startupProbe
↓ 等待程式完成初始化
↓ startupProbe 成功
↓ 開始執行另外兩種 Probe
```

```text
├── livenessProbe
    └── readinessProbe
```

### startupProbe 成功之前

**startupProbe：**

持續檢查。

**livenessProbe：**

尚未開始檢查。

**readinessProbe：**

尚未開始檢查。

### startupProbe 成功之後

**startupProbe：**

停止檢查，直到 Container 再次啟動。

**livenessProbe：**

持續檢查程式是否存活。

**readinessProbe：**

持續檢查程式是否可以提供服務。

**注意：**

livenessProbe 與 readinessProbe 沒有必須誰先成功的關係。

兩者可以各自進行檢查。

三種 Probe 都不是 Kubernetes 必填欄位。

可以依照應用程式需求決定使用哪些 Probe。

### 沒有 startupProbe 的情況

```text
vLLM 啟動
↓ 模型載入中
↓ livenessProbe 開始檢查
↓ 模型還沒載入，健康檢查失敗
↓ 達到 failureThreshold
↓ Container 重啟
↓ 重新載入模型
↓ 再次失敗
```

**結果：**

vLLM 可能永遠無法完成模型載入。

### 有 startupProbe 的情況

```text
vLLM 啟動
↓ 模型載入中
↓ startupProbe 持續檢查
↓ 暫時不執行另外兩種 Probe
↓ 模型載入完成
↓ startupProbe 成功
↓ livenessProbe 與 readinessProbe 開始執行
↓ 正常提供服務
```

<a id="s3"></a>

## 三、Running 與 Ready 的差異

**假設：**

```bash
kubectl get pods -n rag
```

```text
NAME          READY   STATUS    RESTARTS
fastapi-abc   0/1     Running   0
fastapi-def   1/1     Running   0
fastapi-ghi   1/1     Running   0
```

**fastapi-abc：**

Container 正在執行。

但是尚未 Ready。

**fastapi-def：**

Container 正在執行。

而且已經 Ready。

**fastapi-ghi：**

Container 正在執行。

而且已經 Ready。

| Pod | Container 執行中 | 可接收一般 Service 流量 |
|-------------|------------------|--------------------------|
| fastapi-abc | 是 | 否 |
| fastapi-def | 是 | 是 |
| fastapi-ghi | 是 | 是 |

**核心觀念：**

Running 不等於 Ready。

### 常見 Pod 狀態

| 情境 | 狀態 |
|------------------------------|-----------------------|
| 找不到足夠 GPU 的 Node | Pending |
| Container 正在載入模型 | Running、Not Ready |
| readinessProbe 持續失敗 | Running、Not Ready |
| 應用程式完成啟動且就緒 | Running、Ready |
| Container 持續崩潰或重啟 | 可能 CrashLoopBackOff |

**注意：**

CrashLoopBackOff 是 kubectl 常見的狀態顯示， 不是 Kubernetes Pod Phase 的正式種類。

Ready 則是 Pod 的就緒條件。

<a id="s4"></a>

## 四、readinessProbe 與 Service 的關係

假設 FastAPI 有三個 Pod。

```text
FastAPI Service
    ├── Pod 1：Ready
    ├── Pod 2：Ready
    └── Pod 3：Ready
```

三個 Pod 都可以接收一般 Service 流量。

**如果 Pod 2 readinessProbe 持續失敗：**

```text
FastAPI Service
    ├── Pod 1：Ready
    ├── Pod 2：Not Ready（暫停流量）
    └── Pod 3：Ready
```

此時 Service 預期只有兩個可用後端。

**完整運作流程：**

```text
Kubelet 執行 readinessProbe
↓ 達到失敗門檻
↓ Container 就緒狀態改變
↓ Pod Ready 狀態更新
↓ EndpointSlice 的端點就緒資訊更新
↓ Service 網路轉發機制避開未就緒的後端
```

**注意：**

EndpointSlice 不一定會將 Pod IP 完全刪除。

可能仍然保留該 Endpoint， 但將 ready 條件標記為 false。

### readinessProbe 恢復成功

```text
Pod 2 readinessProbe 恢復成功
↓ Pod Ready
↓ EndpointSlice 更新
↓ 重新成為可用後端
↓ 重新接收一般 Service 流量
```

**不需要：**

- 刪除 Pod。
- 重新建立 Deployment。
- 重新 Build Docker Image。
- 修改 Service Selector。

### readinessProbe 不是防火牆

Not Ready 主要影響一般 Service 流量分配。

**不代表：**

- Pod IP 無法直接存取。
- 所有既有 TCP 連線會立即中斷。
- NetworkPolicy 自動封鎖該 Pod。

另外，某些特殊 Service 設定， 例如 publishNotReadyAddresses， 可能具有不同的端點發布行為。

<a id="s5"></a>

## 五、Probe 的檢查方式

**Probe 種類：**

- startupProbe
- livenessProbe
- readinessProbe

**Probe 檢查方式：**

- httpGet
- tcpSocket
- exec
- grpc

這兩件事不一樣。

**Probe 種類：**

決定檢查失敗後要如何處理。

**Probe 檢查方式：**

決定如何檢查應用程式。

### 1. HTTP Probe

```yaml
livenessProbe:
  httpGet:
    path: /health
    port: 8000
  periodSeconds: 10
```

代表 Kubelet 定期對 Pod 發送 HTTP GET Request。

**假設 Pod IP：**

10.244.1.5

**實際檢查：**

GET http://10.244.1.5:8000/health

| HTTP Status Code | 檢查結果 |
|------------------|----------|
| 200 | 成功 |
| 201 | 成功 |
| 301 | 成功範圍 |
| 404 | 失敗 |
| 500 | 失敗 |
| 503 | 失敗 |
| Timeout | 失敗 |

**一般 HTTP Probe 成功狀態碼範圍：**

200～399

HTTP Redirect 另有特定處理規則。

正式健康檢查建議直接回傳明確的 200 或 503。

### HTTP Probe 是否需要經過 Service？

不需要。

**一般使用者存取：**

```text
Service Port 80
↓ Service TargetPort 8000
↓ FastAPI Pod Port 8000
```

**Kubelet 健康檢查：**

```text
Kubelet
↓ FastAPI Pod IP:8000
↓ GET /health
```

即使沒有 Service， Probe 仍然可以正常進行檢查。

**假設 FastAPI 只監聽：**

8000

**但是 Probe 設定：**

```yaml
httpGet:
  path: /health
  port: 80
```

即使 Service 的 Port 是 80， Probe 仍然無法藉由 Service 自動轉發至 8000。

因為 Probe 預設直接檢查 Pod。

### 2. TCP Probe

```yaml
readinessProbe:
  tcpSocket:
    port: 5432
  periodSeconds: 5
```

代表 Kubelet 嘗試建立 TCP 連線。

如果 5432 Port 可以成功建立 TCP 連線， 就視為檢查成功。

**適合：**

- PostgreSQL。
- Redis。
- 一般 TCP 服務。

**但是：**

TCP 連線成功，不代表 SQL 一定可以正常執行。

TCP Probe 只能確認連線埠是否可以連接， 不能完整驗證應用程式的業務功能。

### 3. Exec Probe

```yaml
readinessProbe:
  exec:
    command:
      - pg_isready
      - -h
      - "127.0.0.1"
      - -p
      - "5432"
  periodSeconds: 5
```

**代表在 Container 內執行：**

pg_isready -h 127.0.0.1 -p 5432

透過指令 Exit Code 判斷結果。

**Exit Code 0：**

成功。

**非零 Exit Code：**

失敗。

**注意：**

指令必須存在於 Container Image 裡面。

pg_isready 可以檢查 PostgreSQL 是否接受連線， 但不代表所有 SQL、權限及資料內容都正常。

### 4. gRPC Probe

適合使用 gRPC Health Checking Protocol 的服務。

目前先掌握 HTTP、TCP、Exec 三種即可。

### 檢查方式比較

| 檢查方式 | 實際檢查內容 | 適合用途 |
|-----------|--------------------|------------------|
| httpGet | HTTP Request 結果 | FastAPI、vLLM |
| tcpSocket | TCP 是否可以連線 | PostgreSQL 等 |
| exec | Container 指令結果 | 特殊健康檢查 |
| grpc | gRPC Health Check | gRPC 服務 |

<a id="s6"></a>

## 六、FastAPI 如何提供健康檢查 API？

**Kubernetes 不會自動幫 Python 建立：**

/startup /health /ready

需要由應用程式自行提供。

**FastAPI 概念範例：**

```python
from fastapi import FastAPI, HTTPException
app = FastAPI()
app.state.initialized = False
app.state.accepting_requests = False
@app.get("/startup")
def startup():
    if not app.state.initialized:
        raise HTTPException(status_code=503)
    return {"status": "started"}
@app.get("/health")
def health():
    return {"status": "alive"}
@app.get("/ready")
def ready():
    if not app.state.accepting_requests:
        raise HTTPException(status_code=503)
    return {"status": "ready"}
```

以上只是健康檢查概念範例。

實際應用程式需要在完成初始化後， 正確更新這些狀態。

否則 initialized 與 accepting_requests 會一直是 False。

**例如完成初始化時：**

```python
app.state.initialized = True
app.state.accepting_requests = True
```

**當應用程式暫時無法提供服務時：**

```python
app.state.accepting_requests = False
```

### API 與 Probe 的關係

| FastAPI API | Probe | 用途 |
|-------------|----------------|--------------------|
| /startup | startupProbe | 是否完成初始化 |
| /health | livenessProbe | 是否正常存活 |
| /ready | readinessProbe | 是否可以提供服務 |

這些 API 路徑是自行定義的。

Kubernetes 不強制使用這些名稱。

**例如也可以使用：**

/healthz /livez /readyz

也可以讓不同 Probe 使用相同 HTTP Endpoint， 前提是其行為符合實際檢查需求。

<a id="s7"></a>

## 七、Probe 的重要參數

**完整範例：**

```yaml
livenessProbe:
  httpGet:
    path: /health
    port: 8000
  initialDelaySeconds: 10
  periodSeconds: 5
  timeoutSeconds: 2
  failureThreshold: 3
  successThreshold: 1
```

| 欄位 | 用途 | 預設值 |
|---------------------|------------------------|--------|
| initialDelaySeconds | 開始檢查前的等待時間 | 0 |
| periodSeconds | 大約多久檢查一次 | 10 |
| timeoutSeconds | 單次檢查的逾時限制 | 1 |
| failureThreshold | 連續失敗門檻 | 3 |
| successThreshold | 恢復成功所需連續成功數 | 1 |

### 1. initialDelaySeconds

```yaml
initialDelaySeconds: 10
```

代表 Container 啟動後， 先等待指定時間才開始健康檢查。

如果設定 startupProbe， 另外兩種 Probe 必須等待 startupProbe 成功。

因此實際開始檢查的時間也受到 startupProbe 影響。

### 2. periodSeconds

```yaml
periodSeconds: 5
```

代表大約每五秒檢查一次。

**注意：**

readinessProbe 在 Container 尚未 Ready 時， 可能比設定的 periodSeconds 更頻繁地執行， 以加快恢復 Ready 的速度。

### 3. timeoutSeconds

```yaml
timeoutSeconds: 2
```

代表單次健康檢查最多等待兩秒。

超過時間仍沒有取得成功結果， 該次檢查視為失敗。

### 4. failureThreshold

```yaml
failureThreshold: 3
```

代表需要連續失敗三次， 才達到該 Probe 的失敗門檻。

**例如：**

失敗 失敗 成功 失敗 失敗

總共失敗四次。

但是沒有連續失敗三次， 因此尚未達到 failureThreshold。

**另一個例子：**

成功 失敗 失敗 失敗

最後連續失敗三次。

達到 failureThreshold。

**如果是 livenessProbe：**

終止 Container，依重啟策略處理。

**如果是 readinessProbe：**

將 Container 標記為未就緒， 並影響 Pod Ready 狀態。

### 5. successThreshold

```yaml
successThreshold: 2
```

代表失敗後需要連續成功兩次， 才重新判定為成功。

**startupProbe 與 livenessProbe：**

successThreshold 必須為 1。

**readinessProbe：**

可以設定大於 1 的值。

**例如：**

```yaml
readinessProbe:
  httpGet:
    path: /ready
    port: 8000
  periodSeconds: 5
  failureThreshold: 2
  successThreshold: 3
```

**代表：**

**連續失敗兩次：**

暫停接收一般 Service 流量。

**之後連續成功三次：**

重新成為 Ready。

<a id="s8"></a>

## 八、startupProbe 的啟動容許時間

假設 vLLM 需要五分鐘載入模型。

```yaml
startupProbe:
  httpGet:
    path: /health
    port: 8000
  periodSeconds: 10
  failureThreshold: 60
  timeoutSeconds: 2
```

**名目啟動容許時間：**

periodSeconds × failureThreshold

= 10 × 60

= 600 秒

= 10 分鐘

**注意：**

這是簡化的容許時間估算。

不是精確的 Container 重啟倒數。

實際時間也受到首次探測時間、 timeout、排程及其他因素影響。

### 是否需要等待完整 10 分鐘？

不需要。

**假設：**

startupProbe 容許約 10 分鐘。

vLLM 在第 5 分鐘已經成功完成啟動。

startupProbe 成功後就會停止檢查。

livenessProbe 與 readinessProbe 可以開始執行。

不需要等待到第 10 分鐘。

### 常見配置

| periodSeconds | failureThreshold | 名目容許時間 |
|---------------|------------------|--------------|
| 5 | 24 | 120 秒 |
| 5 | 60 | 300 秒 |
| 10 | 60 | 600 秒 |
| 10 | 90 | 900 秒 |
| 10 | 120 | 1200 秒 |

**實際部署 vLLM 時， 需要根據以下條件調整：**

- 模型大小。
- GPU 數量。
- 模型權重下載時間。
- 模型載入時間。
- 儲存及網路速度。
- CUDA 初始化時間。
- 實際健康檢查 API 的行為。

<a id="s9"></a>

## 額外問題 1：startupProbe 是什麼層級？

**Q：**

startupProbe 是什麼層級？

**答案：**

Container 層級。

三種 Probe 都屬於 Container。

**與以下欄位位於同一層：**

- name
- image
- ports
- env
- envFrom
- volumeMounts

### 完整 Deployment YAML 層級

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: fastapi
  namespace: rag
spec:
  replicas: 3
  strategy:
    type: RollingUpdate
    rollingUpdate:
      maxSurge: 1
      maxUnavailable: 0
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
          startupProbe:
            httpGet:
              path: /startup
              port: 8000
            periodSeconds: 5
            failureThreshold: 24
          livenessProbe:
            httpGet:
              path: /health
              port: 8000
            periodSeconds: 10
          readinessProbe:
            httpGet:
              path: /ready
              port: 8000
            periodSeconds: 5
```

### YAML 層級示意

```text
Deployment
↓ spec
```

```text
├── replicas
    ├── selector
    ├── strategy
    └── template
          ├── metadata
          └── spec
                ├── volumes
                ├── nodeSelector
                ├── restartPolicy
                └── containers
                      ├── name
                      ├── image
                      ├── ports
                      ├── env
                      ├── envFrom
                      ├── volumeMounts
                      ├── startupProbe
                      ├── livenessProbe
                      └── readinessProbe
```

### 欄位層級比較

| 欄位 | 所屬層級 |
|----------------|------------|
| replicas | Deployment |
| selector | Deployment |
| strategy | Deployment |
| rollingUpdate | strategy |
| maxSurge | rollingUpdate |
| maxUnavailable | rollingUpdate |
| volumes | Pod |
| nodeSelector | Pod |
| restartPolicy | Pod |
| containers | Pod |
| image | Container |
| ports | Container |
| env | Container |
| envFrom | Container |
| volumeMounts | Container |
| startupProbe | Container |
| livenessProbe | Container |
| readinessProbe | Container |

### 為什麼 Probe 屬於 Container？

因為一個 Pod 可以有多個 Container。

**例如：**

```text
FastAPI Pod
    ├── FastAPI Container
    └── Logger Container
```

**FastAPI Container：**

可能需要 HTTP Probe。

**Logger Container：**

可能需要 Exec Probe。

兩個 Container 的啟動時間、 健康狀態及檢查方式可能不同。

因此應該各自設定 Probe。

<a id="s10"></a>

## 情境 A：Probe 觀念判斷（20 分）

### A-1. 選擇適當的 Probe（10 分）

| 使用情境 | 正確答案 |
|----------------------------------|----------------|
| vLLM 需要五分鐘完成模型載入 | startupProbe |
| FastAPI 程式卡死，需要重新啟動 | livenessProbe |
| FastAPI 暫時無法提供服務 | readinessProbe |
| 避免未準備好的 Pod 接收流量 | readinessProbe |
| 初始化超過容許時間，需要重新啟動 | startupProbe |

**重要：**

startupProbe 與 livenessProbe 都可能觸發 Container 重啟。

**區別：**

**startupProbe：**

應用程式尚未完成啟動。

**livenessProbe：**

應用程式正常運作期間發生故障。

不能只看到「重啟」就選擇 livenessProbe。

需要先判斷是啟動階段， 還是正常運作階段。

### A-2. 觀念問題（10 分）

**Q1：**

Pod 顯示 Running， 是否代表一定可以接收 Service 流量？

**答案：**

不一定。

還需要符合 Ready 等流量分配條件。

**Q2：**

readinessProbe 持續失敗， 是否會直接造成 Container 重啟？

**答案：**

不會。

readinessProbe 主要負責判斷就緒狀態。

**Q3：**

Deployment 的 livenessProbe 達到失敗門檻， Kubelet 會重啟 Container， 還是直接建立新的 Pod？

**答案：**

重啟 Container。

通常是在原本 Pod 內重新建立 Container。

不是由 livenessProbe 直接建立新的 Pod。

**Q4：**

startupProbe 尚未成功時， 另外兩種 Probe 會開始執行嗎？

**答案：**

不會。

**Q5：**

HTTP Probe 是否一定要透過 Service 才能檢查 Pod？

**答案：**

不需要。

Kubelet 可以直接對 Pod IP 進行檢查。

本情境最終得分：20 / 20

<a id="s11"></a>

## 九、RollingUpdate 與 Recreate

假設 FastAPI 原本有三個 Pod。

**Image：**

rag-fastapi:v1

**現在希望更新為：**

rag-fastapi:v2

**Deployment 有兩種主要更新策略：**

- RollingUpdate。
- Recreate。

### 1. Recreate

**YAML：**

```yaml
spec:
  replicas: 3
  strategy:
    type: Recreate
```

**運作方式：**

**更新前：**

v1 Pod v1 Pod v1 Pod

**先停止舊版本：**

沒有可用 Pod

**再建立新版本：**

v2 Pod v2 Pod v2 Pod

**優點：**

更新時不需要同時保有新舊版本的正常執行副本。

**缺點：**

通常會造成服務中斷。

### 2. RollingUpdate

**YAML：**

```yaml
spec:
  replicas: 3
  strategy:
    type: RollingUpdate
    rollingUpdate:
      maxSurge: 1
      maxUnavailable: 0
```

**運作方式：**

逐步建立新版 Pod， 再逐步減少舊版 Pod。

**更新前：**

v1 v1 v1

**建立一個新版 Pod：**

v1 v1 v1 v2（啟動中）

**等待新版 Pod Available：**

v1 v1 v1 v2

**移除一個舊版 Pod：**

v1 v1 v2

**再建立一個新版 Pod：**

v1 v1 v2 v2（啟動中）

**新版 Pod Available 後， 再移除一個舊版 Pod：**

v1 v2 v2

**重複上述流程，直到：**

v2 v2 v2

### RollingUpdate 與 ReplicaSet 的關係

```text
Deployment
    ├── 舊 ReplicaSet
    │      ├── v1 Pod
    │      ├── v1 Pod
    │      └── v1 Pod
    │
    └── 新 ReplicaSet
            └── v2 Pod
```

**Deployment Controller：**

管理新舊 ReplicaSet 的副本數量。

**ReplicaSet Controller：**

根據各自的 replicas 建立或移除 Pod。

**Scheduler：**

選擇 Pod 部署至哪個 Node。

**Kubelet：**

啟動 Container 並執行 Probe。

當 Pod Template 改變時， Deployment 會建立或使用對應模板的 ReplicaSet， 進行更新。

### 新舊版本會同時接收流量嗎？

會有可能。

**假設 Service：**

```yaml
selector:
  app: fastapi
```

**舊版 Pod：**

```yaml
labels:
  app: fastapi
```

**新版 Pod：**

```yaml
labels:
  app: fastapi
```

只要新舊版本都符合 Service Selector， 且符合就緒等流量分配條件， Service 就可能同時將流量分配給新舊版本。

**因此正式 RollingUpdate 需要注意：**

- API 是否向下相容。
- Database Schema 是否相容。
- Session 是否能跨版本使用。
- 新舊版本是否可以共用資料。
- 資料格式是否相容。

<a id="s12"></a>

## 十、maxSurge 與 maxUnavailable

### 1. maxSurge

```yaml
maxSurge: 1
```

代表 RollingUpdate 過程中， 可以超過期望 replicas 額外建立一個 Pod。

**例如：**

```yaml
replicas: 3
maxSurge: 1
```

**Pod 目標上限：**

3 + 1 = 4

### 2. maxUnavailable

```yaml
maxUnavailable: 1
```

代表更新過程中， 允許比期望 replicas 少一個 Available Pod。

**例如：**

```yaml
replicas: 3
maxUnavailable: 1
```

**Available 下限：**

3 - 1 = 2

### 3. Ready 與 Available 的差異

**Ready：**

Pod 已符合就緒條件。

**Available：**

Pod 已經 Ready， 並且持續符合 minReadySeconds 等要求。

**例如：**

```yaml
spec:
  minReadySeconds: 10
```

代表 Pod 需要持續 Ready 至少指定時間， 才能被 Deployment 計為 Available。

minReadySeconds 預設為 0。

因此在本題預設情境中， Ready Pod 通常可以很快成為 Available Pod。

### 4. 計算公式

**Pod 目標上限：**

replicas + maxSurge

**Available 下限：**

replicas - maxUnavailable

**例如：**

```yaml
replicas: 5
maxSurge: 2
maxUnavailable: 1
```

**Pod 目標上限：**

5 + 2 = 7

**Available 下限：**

5 - 1 = 4

**注意：**

這是更新策略的正常控制目標。

不是保證任何時候都一定維持該數量。

**例如：**

- Pod 非預期故障。
- Node 故障。
- 健康檢查失敗。
- Pod 尚未完成終止。

都可能造成實際數量與目標不同。

尚在 Terminating 的 Pod， 也可能暫時讓實際 Pod 數量超過目標上限。

### 5. 百分比取整規則

**maxSurge：**

無條件進位。

**maxUnavailable：**

無條件捨去。

**例如：**

```yaml
replicas: 3
maxSurge: 25%
maxUnavailable: 25%
```

**maxSurge：**

3 × 25% = 0.75

**無條件進位：**

1

**maxUnavailable：**

3 × 25% = 0.75

**無條件捨去：**

0

**Pod 目標上限：**

3 + 1 = 4

**Available 下限：**

3 - 0 = 3

### 6. Deployment 預設更新策略

Deployment 預設使用 RollingUpdate。

**預設值：**

```yaml
strategy:
  type: RollingUpdate
  rollingUpdate:
    maxSurge: 25%
    maxUnavailable: 25%
```

兩者不能同時設定為 0。

如果非零百分比因取整造成兩者皆為 0， 控制器會調整計算結果以允許更新。

本題主要先掌握一般百分比計算。

<a id="s13"></a>

## 情境 B：FastAPI Probe 與 Deployment YAML（30 分）

### B-1. 撰寫完整 Deployment（25 分）

**假設 FastAPI 已經提供：**

GET /startup GET /health GET /ready

**基本部署需求：**

| 項目 | 需求 |
|-----------------|----------------|
| Deployment Name | fastapi |
| Namespace | rag |
| Replicas | 3 |
| Selector | app: fastapi |
| Pod Label | app: fastapi |
| Container Name | fastapi |
| Image | rag-fastapi:v2 |
| Container Port | 8000 |
| ConfigMap | rag-config |
| Secret | rag-secret |
| 注入方式 | envFrom |

**更新策略：**

| 項目 | 需求 |
|----------------|---------------|
| strategy | RollingUpdate |
| maxSurge | 1 |
| maxUnavailable | 0 |

**startupProbe：**

| 項目 | 需求 |
|------------------|----------|
| 檢查方式 | httpGet |
| path | /startup |
| port | 8000 |
| periodSeconds | 5 |
| timeoutSeconds | 2 |
| failureThreshold | 24 |

**livenessProbe：**

| 項目 | 需求 |
|------------------|---------|
| 檢查方式 | httpGet |
| path | /health |
| port | 8000 |
| periodSeconds | 10 |
| timeoutSeconds | 2 |
| failureThreshold | 3 |

**readinessProbe：**

| 項目 | 需求 |
|------------------|---------|
| 檢查方式 | httpGet |
| path | /ready |
| port | 8000 |
| periodSeconds | 5 |
| timeoutSeconds | 2 |
| failureThreshold | 2 |
| successThreshold | 1 |

**完整正確 YAML：**

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: fastapi
  namespace: rag
spec:
  replicas: 3
  strategy:
    type: RollingUpdate
    rollingUpdate:
      maxSurge: 1
      maxUnavailable: 0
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
          image: rag-fastapi:v2
          ports:
            - containerPort: 8000
          envFrom:
            - configMapRef:
                name: rag-config
            - secretRef:
                name: rag-secret
          startupProbe:
            httpGet:
              path: /startup
              port: 8000
            periodSeconds: 5
            timeoutSeconds: 2
            failureThreshold: 24
          livenessProbe:
            httpGet:
              path: /health
              port: 8000
            periodSeconds: 10
            timeoutSeconds: 2
            failureThreshold: 3
          readinessProbe:
            httpGet:
              path: /ready
              port: 8000
            periodSeconds: 5
            timeoutSeconds: 2
            failureThreshold: 2
            successThreshold: 1
```

**完整資源關係：**

```text
Deployment：fastapi
↓ RollingUpdate Strategy
↓ ReplicaSet
↓ 3 個 FastAPI Pod
↓ Container：fastapi
```

```text
├── Image：rag-fastapi:v2
    ├── ConfigMap：rag-config
    ├── Secret：rag-secret
    ├── Container Port：8000
    ├── startupProbe
    ├── livenessProbe
    └── readinessProbe
```

**注意：**

strategy 與 template 位於同一個 Deployment spec 層級。

三種 Probe 屬於 Container 層級。

envFrom 與 ports 同樣屬於 Container 層級。

本小題得分：25 / 25

### B-2. Probe 行為判斷（5 分）

**Q1：**

startupProbe 的名目啟動容許時間 大約是多少秒？

**答案：**

5 × 24 = 120 秒。

約兩分鐘。

**Q2：**

livenessProbe 連續失敗兩次， 是否已經達到重啟門檻？

**答案：**

還沒有。

failureThreshold 為 3。

**Q3：**

readinessProbe 連續失敗兩次， Pod 是否仍可能維持 Running？

**答案：**

可以。

readinessProbe 不會直接重啟 Container。

Pod 可能維持 Running、Not Ready。

**Q4：**

/ready 持續回傳 HTTP 503， 是否屬於檢查成功？

**答案：**

不是。

HTTP 503 屬於健康檢查失敗。

**Q5：**

如果 Probe 的 port 改成 80， 但 FastAPI 只監聽 8000， 即使 Service 的 port 是 80， Probe 能否成功？

**答案：**

不能。

Probe 預設直接存取 Pod， 不經過 Service 的 Port 轉發。

本情境最終得分：30 / 30

<a id="s14"></a>

## 情境 C：RollingUpdate 與 GPU 資源判斷（25 分）

### C-1. 計算更新期間 Pod 數量（10 分）

**假設：**

- Cluster 資源充足。
- 沒有額外故障。
- 不計入 Terminating Pod。

**正確答案：**

| replicas | maxSurge | maxUnavailable | 目標上限 | Available 下限 |
|----------|----------|----------------|----------|----------------|
| 3 | 1 | 0 | 4 | 3 |
| 5 | 2 | 1 | 7 | 4 |
| 8 | 25% | 25% | 10 | 6 |
| 3 | 25% | 25% | 4 | 3 |
| 10 | 30% | 20% | 13 | 8 |

**第 1 題：**

3 + 1 = 4

3 - 0 = 3

**第 2 題：**

5 + 2 = 7

5 - 1 = 4

**第 3 題：**

8 × 25% = 2

8 + 2 = 10

8 - 2 = 6

**第 4 題：**

3 × 25% = 0.75

**maxSurge：**

進位至 1。

**maxUnavailable：**

捨去至 0。

3 + 1 = 4

3 - 0 = 3

**第 5 題：**

10 × 30% = 3

10 × 20% = 2

10 + 3 = 13

10 - 2 = 8

### C-2. RollingUpdate 行為（5 分）

**假設：**

```yaml
replicas: 3
strategy:
  type: RollingUpdate
  rollingUpdate:
    maxSurge: 1
    maxUnavailable: 0
```

原本三個 v1 Pod 都正常。

**Q1：**

更新 Image 至 v2， Deployment 會不會建立或使用 對應新 Pod Template 的 ReplicaSet？

**答案：**

會。

**Q2：**

更新初期是否可以額外建立一個 v2 Pod？

**答案：**

可以。

因為 maxSurge 為 1。

**Q3：**

如果第一個 v2 Pod 一直 Not Ready， 是否可以繼續移除所有正常的 v1 Pod？

**答案：**

不可以。

因為 maxUnavailable 為 0。

正常更新策略要求維持三個 Available Pod。

**Q4：**

v1 與 v2 Pod 是否可能同時接收 Service 流量？

**答案：**

可能。

只要兩者都符合 Service Selector， 並且符合就緒等流量分配條件。

**Q5：**

如果將更新策略改成 Recreate， 是否通常會造成服務中斷？

**答案：**

會。

因為 Recreate 會先停止舊版本， 再建立新版本。

### C-3. GPU Server 情境（10 分）

假設公司有三張 GPU。

每個 vLLM Pod 需要一張 GPU。

目前三張 GPU 都被舊版 vLLM 使用。

GPU 1：vLLM v1

GPU 2：vLLM v1

GPU 3：vLLM v1

**Deployment 設定：**

```yaml
replicas: 3
strategy:
  type: RollingUpdate
  rollingUpdate:
    maxSurge: 1
    maxUnavailable: 0
```

現在希望更新 Image。

**Q1：**

新建立的 vLLM v2 Pod 可能會處於什麼狀態？

**答案：**

Pending。

**假設 Pod 有正式申請 GPU：**

```yaml
resources:
  limits:
    nvidia.com/gpu: 1
```

Scheduler 找不到有足夠 GPU 的 Node。

因此 Pod 無法完成排程。

**Q2：**

為什麼 RollingUpdate 可能無法繼續進行？

**答案：**

因為三張 GPU 都已被舊版 Pod 使用。

新版 Pod 無法取得 GPU。

但是 maxUnavailable 為 0， 更新策略又不能先移除正常舊版 Pod 而降低 Available 數量。

因此更新可能停滯。

**Q3：**

如果無法增加 GPU， 應該如何修改 maxSurge 與 maxUnavailable， 讓 Kubernetes 可以先移除一個舊 Pod？

**建議答案：**

```yaml
strategy:
  type: RollingUpdate
  rollingUpdate:
    maxSurge: 0
    maxUnavailable: 1
```

**原本：**

```yaml
maxSurge: 1
maxUnavailable: 0
```

**修改後：**

不額外增加第四個期望副本。

允許先降低一個 Available Pod， 讓舊 Pod 釋放 GPU。

**補充：**

維持 maxSurge: 1， 只將 maxUnavailable 修改為 1， 也可能讓更新繼續進行。

但 maxSurge: 0 更符合本題 沒有額外 GPU 的資源條件。

**Q4：**

這樣修改是否可能降低更新期間的推論容量？

**答案：**

會。

更新期間可能暫時只有兩個可用 vLLM Pod。

**Q5：**

修改 GPU Monitor DaemonSet 的 replicas， 能否解決 GPU 不足？

**答案：**

不能。

DaemonSet 沒有 replicas 欄位。

GPU 資源不足必須從 GPU 資源需求、 排程及更新策略等方面解決。

### GPU RollingUpdate 流程

**更新前：**

GPU 1：v1 GPU 2：v1 GPU 3：v1

**先移除一個舊版 Pod：**

GPU 1：v1 GPU 2：v1 GPU 3：空閒

**建立新版 Pod：**

GPU 1：v1 GPU 2：v1 GPU 3：v2（載入模型）

**等待新版 Pod Ready / Available：**

GPU 1：v1 GPU 2：v1 GPU 3：v2

繼續逐步替換其他舊版 Pod。

**最終：**

GPU 1：v2 GPU 2：v2 GPU 3：v2

**前提：**

舊 Pod 終止後可以正常釋放 GPU。

新版 Pod 可以取得 GPU 並正常啟動。

本情境最終得分：25 / 25

<a id="s15"></a>

## 十一、GPU 不足與模型未載入完成的差異

這兩個情境很容易搞混。

**完整 Pod 運作流程：**

```text
Deployment
↓ ReplicaSet
↓ 建立 Pod
↓ Scheduler 選擇 Node
↓ 檢查 CPU、Memory、GPU 等資源
↓ 成功排程
↓ Kubelet 準備及啟動 Container
↓ 模型載入
↓ startupProbe 成功
↓ readinessProbe 成功
↓ 開始接收一般 Service 流量
```

### 情境一：沒有足夠 GPU

Scheduler 無法找到可用 Node。

Pod 尚未成功排程。

Container 尚未啟動。

**結果：**

Pending

此時修改 startupProbe 的時間， 通常無法解決 GPU 排程資源不足。

### 情境二：已經取得 GPU

Scheduler 成功排程。

Container 已經啟動。

但是模型仍然載入中。

**結果可能是：**

Running、Not Ready

此時可以透過適當的 startupProbe 提供足夠的模型載入時間。

### 比較

| 問題 | 主要元件 | 解決方向 |
|--------------|----------------|------------------|
| 沒有 GPU | Scheduler | 資源及排程策略 |
| 模型載入太慢 | startupProbe | 增加啟動容許時間 |
| 程式卡死 | livenessProbe | 重啟 Container |
| 暫時不能服務 | readinessProbe | 暫停流量分配 |

<a id="s16"></a>

## 十二、Rollback 與 Deployment 歷史版本

**假設原本 Deployment：**

**Image：**

rag-fastapi:v1

**更新後：**

rag-fastapi:v2

但是 v2 有 Bug。

可以透過 Rollback 回到歷史 Pod Template。

### 1. 更新 Image

```bash
kubectl set image deployment/fastapi fastapi=rag-fastapi:v2 -n rag
```

**指令格式：**

```bash
kubectl set image \
  deployment/DEPLOYMENT_NAME \
  CONTAINER_NAME=IMAGE \
  -n NAMESPACE
```

**本例：**

**Deployment Name：**

fastapi

**Container Name：**

fastapi

**Image：**

rag-fastapi:v2

**Namespace：**

rag

### 2. 查看更新進度

```bash
kubectl rollout status deployment/fastapi -n rag
```

### 3. 查看歷史版本

```bash
kubectl rollout history deployment/fastapi -n rag
```

**假設輸出：**

REVISION 1 2 3

**查看指定 Revision：**

```bash
kubectl rollout history deployment/fastapi --revision=1 -n rag
```

### 4. 回到上一個版本

```bash
kubectl rollout undo deployment/fastapi -n rag
```

### 5. 回到指定 Revision

```bash
kubectl rollout undo deployment/fastapi --to-revision=1 -n rag
```

**注意：**

Revision 不一定等於 Docker Image 的 Tag。

**Revision 1：**

可能使用 rag-fastapi:v1。

**Revision 2：**

可能只是修改 Probe。

**Revision 3：**

可能使用 rag-fastapi:v2。

只要 Pod Template 發生對應變更， 就可能形成新的部署 Revision。

因此正式環境應先查看 rollout history， 確認要還原的 Revision。

### 6. 重新部署目前版本

```bash
kubectl rollout restart deployment/fastapi -n rag
```

這個指令不是回滾。

它會修改 Pod Template 的重啟時間註記， 以目前設定觸發新的部署更新。

**適合：**

- ConfigMap 更新後重新取得環境變數。
- Secret 更新後重新取得環境變數。
- 需要重新建立 Container。
- 需要使用目前設定重新部署。

### 7. 歷史版本保留數量

**Deployment 可以設定：**

```yaml
spec:
  revisionHistoryLimit: 10
```

此欄位控制保留多少個舊 ReplicaSet， 供歷史部署版本管理及回滾使用。

預設為 10。

如果舊 ReplicaSet 歷史已被清理， 就不能假設仍能透過 rollout undo 還原至該歷史版本。

### 8. 更新失敗是否會自動 Rollback？

不一定，而且原生 Deployment 不會單純因為進度逾時而自動執行 Rollback。

**可以設定：**

```yaml
spec:
  progressDeadlineSeconds: 600
```

**如果更新長時間沒有取得進展， Deployment 可能回報：**

ProgressDeadlineExceeded

但需要使用者或額外部署控制工具 決定是否進行回滾。

<a id="s17"></a>

## 十三、Rollback 可以還原哪些內容？

**最重要的觀念：**

Deployment Rollback 還原歷史 Pod Template。

**也就是：**

spec.template

不是還原整個 Kubernetes Cluster。

### 可以還原的項目

| 設定 | 是否能還原 |
|--------------------------|------------|
| Container Image | 是 |
| Container command | 是 |
| Container args | 是 |
| env 直接設定值 | 是 |
| envFrom 引用名稱 | 是 |
| startupProbe | 是 |
| livenessProbe | 是 |
| readinessProbe | 是 |
| Pod Template Labels | 是 |
| VolumeMount | 是 |
| Pod Template 的 PVC 引用 | 是 |

### 不能直接還原的項目

| 設定 | 是否能還原 |
|-----------------------|------------|
| Deployment replicas | 否 |
| Deployment strategy | 否 |
| ConfigMap 實際內容 | 否 |
| Secret 實際內容 | 否 |
| Service 設定 | 否 |
| PVC 實際檔案 | 否 |
| PV 底層儲存資料 | 否 |
| PostgreSQL 實際資料 | 否 |
| Vector DB 實際資料 | 否 |

**注意：**

可以還原 PVC 的引用名稱， 不代表可以還原該 PVC 內的資料。

**例如：**

**原本引用：**

```yaml
claimName: document-pvc-v1
```

**後來修改為：**

```yaml
claimName: document-pvc-v2
```

Rollback 可以讓 Pod Template 重新引用 document-pvc-v1。

但是 document-pvc-v1 裡面的資料， 仍然是它目前實際保存的內容。

Kubernetes 不會因此自動還原 PVC 歷史檔案。

<a id="s18"></a>

## 情境 D：故障排查（15 分）

### D-1. FastAPI Not Ready（5 分）

**假設：**

```text
NAME          READY   STATUS    RESTARTS
fastapi-abc   0/1     Running   0
fastapi-def   1/1     Running   0
fastapi-ghi   1/1     Running   0
```

已知 fastapi-abc 的 readinessProbe 持續失敗。

**Q1：**

fastapi-abc 的 Container 是否仍在執行？

**答案：**

是。

**Q2：**

一般 ClusterIP Service 是否應繼續將 新流量分配給 fastapi-abc？

**答案：**

不應該。

**Q3：**

目前 Service 預期有幾個可用後端？

**答案：**

2 個。

**Q4：**

readinessProbe 恢復成功後， 是否一定要刪除 Pod 才能恢復流量？

**答案：**

不需要。

Pod 恢復 Ready 後， 可以重新成為 Service 的可用後端。

**Q5：**

如果 PostgreSQL 故障， 但 FastAPI 本身正常， 通常應該讓 readinessProbe 還是 livenessProbe 反映必要依賴不可用？

**答案：**

readinessProbe。

### D-2. vLLM 不斷重啟（5 分）

假設 vLLM 需要四分鐘完成模型載入。

**但是只設定：**

```yaml
livenessProbe:
  httpGet:
    path: /health
    port: 8000
  periodSeconds: 5
  failureThreshold: 3
```

模型載入期間 /health 無法正常回應。

**Q1：**

為什麼 vLLM 可能不斷重啟？

**答案：**

模型尚未完成載入。

但是 livenessProbe 已經開始檢查。

連續失敗三次後， 達到失敗門檻並觸發 Container 重啟。

重啟後又重新載入模型， 因此可能持續循環。

**Q2：**

應該新增哪一種 Probe？

**答案：**

startupProbe。

**Q3：**

撰寫 Probe YAML。

**要求：**

- 檢查 /health。
- Port 8000。
- 每 10 秒檢查一次。
- 容許約 600 秒啟動時間。

**正確 YAML：**

```yaml
startupProbe:
  httpGet:
    path: /health
    port: 8000
  periodSeconds: 10
  timeoutSeconds: 2
  failureThreshold: 60
```

**名目啟動容許時間：**

10 × 60 = 600 秒。

原本只需要四分鐘載入模型。

因此有額外的啟動緩衝時間。

### D-3. 版本回滾與 ConfigMap（5 分）

**假設原本：**

Image：rag-fastapi:v1

**ConfigMap：**

LOG_LEVEL=INFO

**後來修改：**

Image：rag-fastapi:v2

**ConfigMap：**

LOG_LEVEL=DEBUG

現在發現 v2 有 Bug。

**執行：**

```bash
kubectl rollout undo deployment/fastapi -n rag
```

假設上一個 Revision 使用 v1， 且新 Pod 都透過 envFrom 讀取同一份 ConfigMap。

**Q1：**

回滾後的 Image 是什麼？

**答案：**

rag-fastapi:v1

**Q2：**

新建立的 Container 取得的 LOG_LEVEL 是 INFO 還是 DEBUG？

**答案：**

DEBUG。

**Q3：**

Rollback 是否會自動還原 ConfigMap？

**答案：**

不會。

新 Container 會讀取目前 ConfigMap 的內容。

**Q4：**

Rollback 是否會自動還原 PostgreSQL 的資料？

**答案：**

不會。

**Q5：**

如果要同時恢復 LOG_LEVEL， 應該如何處理？

**答案：**

另外將 ConfigMap 修改回 INFO。

並讓使用 envFrom 的 Container 重新取得設定。

可以在 Rollback 之前先修改 ConfigMap。

如果已經完成 Rollback， 則修改 ConfigMap 後再進行 rollout restart。

本情境最終得分：15 / 15

<a id="s19"></a>

## 額外問題 2：PostgreSQL 掛掉，為什麼不使用 livenessProbe？

**假設：**

FastAPI 本身正常。

但是 PostgreSQL 暫時無法連線。

**如果將 PostgreSQL 連線狀態 放進 livenessProbe：**

```text
PostgreSQL 故障
↓ FastAPI livenessProbe 失敗
↓ FastAPI Container 重啟
↓ PostgreSQL 仍然故障
↓ FastAPI 再次重啟
↓ 持續循環
```

**結果：**

FastAPI 重啟了很多次。

但是 PostgreSQL 仍然沒有恢復。

**可能造成：**

- 不必要的 Container 重啟。
- 更多 CPU、Memory 資源消耗。
- FastAPI 初始化反覆執行。
- 所有 FastAPI 副本同時出現問題。
- 故障範圍擴大。

### 比較合理的設計

**livenessProbe：**

檢查 FastAPI 程式本身是否正常。

**readinessProbe：**

檢查 FastAPI 是否具備提供服務的必要條件。

**如果 PostgreSQL 是必要依賴：**

```text
PostgreSQL 故障
↓ FastAPI readinessProbe 失敗
↓ FastAPI Pod Not Ready
↓ 暫停一般 Service 新流量
↓ FastAPI Container 繼續執行
↓ PostgreSQL 恢復
↓ readinessProbe 成功
↓ 重新接收流量
```

### 小學生版

**FastAPI：**

餐廳員工。

**PostgreSQL：**

食材供應商。

**使用者：**

餐廳客人。

食材供應商出問題時， 不應該一直把正常員工換掉。

應該暫停提供需要這些食材的餐點， 等待供應商恢復。

**核心判斷：**

重啟這個 Container， 能不能解決目前發生的問題？

如果不能， 通常就不應該用 livenessProbe 觸發重啟。

**注意：**

不是所有外部服務故障都必須讓 整個 FastAPI Pod Not Ready。

如果部分 API 仍可以正常服務， 可能更適合由應用程式提供降級服務。

應根據實際業務需求設計 readiness。

<a id="s20"></a>

## 額外問題 3：Rollback 為什麼不會還原 ConfigMap？

Deployment 只保存 Pod Template 裡面的引用。

**例如：**

```yaml
containers:
  - name: fastapi
    image: rag-fastapi:v1
    envFrom:
      - configMapRef:
          name: rag-config
```

**Deployment 記錄的是：**

使用 rag-config。

不是將整份 rag-config 的內容 複製到每個歷史 ReplicaSet 裡面。

### 原本版本

**ReplicaSet Revision 1：**

Image：rag-fastapi:v1

ConfigMap Reference：rag-config

**獨立 ConfigMap：**

LOG_LEVEL=INFO

### 更新後

**ReplicaSet Revision 2：**

Image：rag-fastapi:v2

ConfigMap Reference：rag-config

**獨立 ConfigMap：**

LOG_LEVEL=DEBUG

### Rollback 後

**Deployment：**

Image：rag-fastapi:v1

ConfigMap Reference：rag-config

**獨立 ConfigMap：**

LOG_LEVEL=DEBUG

**因此新 Container 取得：**

Image：rag-fastapi:v1

LOG_LEVEL=DEBUG

### Rollback 前後比較

| 項目 | 原本 | 更新後 | Rollback 後 |
|------------------|------|--------|-------------|
| Image | v1 | v2 | v1 |
| ConfigMap | INFO | DEBUG | DEBUG |
| Secret 實際內容 | 舊值 | 新值 | 新值 |
| PostgreSQL 資料 | 舊值 | 新值 | 新值 |
| PVC 檔案 | 舊值 | 新值 | 新值 |

假設這些獨立資源都已另外發生修改。

<a id="s21"></a>

## 額外問題 4：如何同時還原 Image 與 ConfigMap？

### 方法一：尚未執行 Rollback

**第一步：**

將 ConfigMap 修改回原本設定。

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

**第二步：**

套用 ConfigMap。

```bash
kubectl apply -f configmap.yaml
```

**第三步：**

回滾 Deployment。

```bash
kubectl rollout undo deployment/fastapi -n rag
```

**第四步：**

確認更新完成。

```bash
kubectl rollout status deployment/fastapi -n rag
```

**第五步：**

確認環境變數。

```bash
kubectl exec deployment/fastapi -n rag -- printenv LOG_LEVEL
```

**預期：**

INFO

**前提：**

ConfigMap 設定已正確傳播， 且新 Container 確實重新取得設定。

### 方法二：已經完成 Rollback

**先修改 ConfigMap：**

```bash
kubectl apply -f configmap.yaml
```

**再重新部署目前版本：**

```bash
kubectl rollout restart deployment/fastapi -n rag
```

**確認更新完成：**

```bash
kubectl rollout status deployment/fastapi -n rag
```

**確認環境變數：**

```bash
kubectl exec deployment/fastapi -n rag -- printenv LOG_LEVEL
```

**原因：**

envFrom 注入的是 Container 啟動時取得的環境變數。

修改 ConfigMap 不會直接更新 已經執行中的 Container 環境變數。

**注意：**

kubectl exec deployment/fastapi 會選擇一個 Pod。

如果要確認三個 FastAPI Pod 都已取得相同的 LOG_LEVEL， 應逐一驗證。

<a id="s22"></a>

## 情境 E：kubectl 操作（10 分）

假設所有應用程式都位於 rag Namespace。

### E-1. 查看所有 Deployment

```bash
kubectl get deployment -n rag
```

### E-2. 查看所有 Pod 與所在 Node

```bash
kubectl get pods -n rag -o wide
```

### E-3. 查看 fastapi-abc Pod 詳細資訊

```bash
kubectl describe pod fastapi-abc -n rag
```

### E-4. 查看 fastapi-abc Pod Logs

```bash
kubectl logs pod/fastapi-abc -n rag
```

**或者：**

```bash
kubectl logs fastapi-abc -n rag
```

### E-5. 查看 fastapi-abc 中 fastapi Container 前一次執行的 Logs

```bash
kubectl logs pod/fastapi-abc -c fastapi -n rag --previous
```

**參數：**

-c fastapi

指定 Container 名稱。

--previous

查看同一 Pod 中該 Container 前一次終止實例的 Logs。

**注意：**

需要前一次 Container 的 Logs 仍然可取得。

不能透過 --previous 查詢所有歷史 Pod 的 Logs。

### E-6. 將 fastapi Deployment 中的 fastapi Container 更新為 rag-fastapi:v3

```bash
kubectl set image deployment/fastapi fastapi=rag-fastapi:v3 -n rag
```

### E-7. 查看 FastAPI Rollout 進度

```bash
kubectl rollout status deployment/fastapi -n rag
```

### E-8. 查看 FastAPI Rollout 歷史

```bash
kubectl rollout history deployment/fastapi -n rag
```

### E-9. 將 FastAPI 回滾至 Revision 1

```bash
kubectl rollout undo deployment/fastapi --to-revision=1 -n rag
```

### E-10. 重新部署 FastAPI 目前版本

```bash
kubectl rollout restart deployment/fastapi -n rag
```

本情境最終得分：10 / 10

<a id="s23"></a>

## 額外問題 5：kubectl get pods 與 -o wide 的差異

**普通指令：**

```bash
kubectl get pods -n rag
```

**假設輸出：**

```text
NAME          READY   STATUS    RESTARTS
fastapi-abc   1/1     Running   0
fastapi-def   1/1     Running   0
```

可以看到基本狀態。

但預設表格不會顯示所在 Node。

**使用：**

```bash
kubectl get pods -n rag -o wide
```

**假設輸出：**

```text
NAME          STATUS    IP           NODE
fastapi-abc   Running   10.244.1.5   worker-1
fastapi-def   Running   10.244.2.8   worker-2
```

**可以看到：**

- Pod IP。
- 所在 Worker Node。
- 其他額外資訊。

未來多台 GPU Server 環境中， 這個指令會非常常用。

<a id="s24"></a>

## 額外問題 6：kubectl set image 如何指定 Container？

**錯誤：**

```bash
kubectl set image deployment/fastapi -c fastapi -n rag CONTAINER_NAME=rag-fastapi:v3
```

**正確：**

```bash
kubectl set image deployment/fastapi fastapi=rag-fastapi:v3 -n rag
```

kubectl set image 不使用 -c 指定 Container。

**而是使用：**

Container Name=Image

### Deployment 內有多個 Container

```yaml
containers:
  - name: api
    image: rag-fastapi:v1
  - name: logger
    image: rag-logger:v1
```

**只更新 API Container：**

```bash
kubectl set image deployment/fastapi api=rag-fastapi:v2 -n rag
```

**只更新 Logger Container：**

```bash
kubectl set image deployment/fastapi logger=rag-logger:v2 -n rag
```

**同時更新兩個 Container：**

```bash
kubectl set image deployment/fastapi api=rag-fastapi:v2 logger=rag-logger:v2 -n rag
```

### 常見 Container 指定方式

**查看 Logs：**

```bash
kubectl logs POD_NAME -c CONTAINER_NAME -n rag
```

**進入 Container：**

```bash
kubectl exec -it POD_NAME -c CONTAINER_NAME -n rag -- sh
```

**更新 Image：**

```bash
kubectl set image deployment/DEPLOYMENT_NAME CONTAINER_NAME=IMAGE -n rag
```

不同 kubectl 子指令具有不同語法。

<a id="s25"></a>

## 額外問題 7：PVC 檔案怎麼還原？ PVC 如何建立不同資料版本？

**Q：**

PVC 檔案怎麼還原？

它是怎樣建立不同資料版本？

**答案：**

PVC 本身不會自動建立資料版本。

也沒有像 Git 一樣的版本控制功能。

Deployment 有 ReplicaSet 保存歷史 Pod Template。

因此可以透過 rollout undo 進行版本回滾。

但是 PVC 只是持久化儲存申請資源。

它沒有內建的檔案歷史版本管理功能。

### 舉例：PVC 裡面有一個 hello.txt

**星期一：**

hello.txt

**內容：**

Hello

**星期二：**

hello.txt

**內容：**

Hello World

**星期三：**

hello.txt

**內容：**

Hello Kubernetes

**星期三的 PVC：**

只保存目前的 hello.txt 內容。

除非事先建立備份、Snapshot， 或底層儲存具有已啟用的版本管理功能。

否則不能假設星期一、星期二的資料仍然存在。

### 執行 Deployment Rollback

```bash
kubectl rollout undo deployment/fastapi -n rag
```

**結果：**

**FastAPI Image：**

可能回到 v1。

**hello.txt：**

仍然是 Hello Kubernetes。

Deployment Rollback 不會還原 PVC 檔案。

### 如何建立不同的資料版本？

**主要有三種方式：**

1. Backup。
2. VolumeSnapshot。
3. 應用程式自行管理版本。

<a id="s26"></a>

## 額外問題 8：Backup 如何保存 PVC 的歷史資料？

**Backup：**

將資料另外保存為可供還原的備份。

**例如：**

使用 CronJob 每天凌晨三點備份文件。

```text
Document PVC
↓ Backup CronJob
↓ Backup Job
↓ Backup Pod
↓ 複製文件至獨立備份儲存
```

**假設原本：**

/app/documents/ ├── a.pdf ├── b.pdf └── c.pdf

每天建立一份備份。

**備份儲存：**

/backup/ ├── documents-2026-12-14.tar.gz ├── documents-2026-12-15.tar.gz └── documents-2026-12-16.tar.gz

這些檔案就是不同時間的備份版本。

如果 12 月 16 日資料被誤刪， 可以選擇 12 月 15 日的備份。

### Backup Restore 概念流程

1. 確認要還原的備份日期。
2. 建立新的 PVC 或準備還原目標。
3. 使用 Restore Job 或備份工具讀取備份檔。
4. 將備份資料還原至新的儲存空間。
5. 驗證資料內容。
6. 停止或協調原本應用程式的寫入。
7. 將應用程式切換至還原後的儲存。
8. 確認服務正常。

**核心觀念：**

不同日期的備份版本， 是備份工具或應用程式建立的。

不是 PVC 自動建立的。

**注意：**

備份應考慮資料一致性。

如果來源檔案在備份期間持續修改， 單純複製可能無法保存一致的資料狀態。

正式環境也應考慮獨立故障域、 備份保留政策及復原測試。

<a id="s27"></a>

## 額外問題 9：VolumeSnapshot 是什麼？

**VolumeSnapshot：**

保存某個時間點的 Volume 狀態。

**小學生版：**

就像幫硬碟的資料拍照。

**假設：**

document-pvc

**12 月 14 日：**

a.pdf b.pdf

建立 Snapshot 1。

**12 月 15 日：**

a.pdf b.pdf c.pdf

建立 Snapshot 2。

**12 月 16 日：**

a.pdf b.pdf c.pdf d.pdf

建立 Snapshot 3。

**完整關係：**

```text
document-pvc
    ├── Snapshot 1：12/14
    ├── Snapshot 2：12/15
    └── Snapshot 3：12/16
```

**如果想還原至 12 月 15 日：**

選擇 Snapshot 2。

**建立新的 PVC：**

document-restore-pvc

**還原後內容：**

a.pdf b.pdf c.pdf

不會包含 Snapshot 建立之後才新增的 d.pdf。

### Snapshot 每次都會複製整顆硬碟嗎？

不一定。

實際方式由底層儲存系統決定。

**例如：**

- Copy-on-Write。
- Redirect-on-Write。
- 增量快照。
- 完整資料複製。

**Copy-on-Write 的簡化概念：**

**原本資料：**

Block A Block B Block C

建立 Snapshot。

之後修改 Block B。

儲存系統保存 Snapshot 所需的舊資料， 並讓目前 Volume 使用修改後的資料。

**Snapshot：**

Block A 舊 Block B Block C

**目前 Volume：**

Block A 新 Block B Block C

因此不一定需要每次完整複製所有資料。

**注意：**

這些底層行為不是 PVC 負責。

由實際 Storage System 與 CSI Driver 實作。

<a id="s28"></a>

## 額外問題 10：如何建立 VolumeSnapshot YAML？

**假設 Cluster 已經具備：**

- 支援 Snapshot 的 CSI Driver。
- Snapshot Controller。
- VolumeSnapshot CRD。
- VolumeSnapshotContent CRD。
- VolumeSnapshotClass CRD。
- 可用的 VolumeSnapshotClass。

**原本 PVC：**

document-pvc

**Namespace：**

rag

**SnapshotClass：**

fast-snapshot

**完整 YAML：**

```yaml
apiVersion: snapshot.storage.k8s.io/v1
kind: VolumeSnapshot
metadata:
  name: document-snapshot-20261215
  namespace: rag
spec:
  volumeSnapshotClassName: fast-snapshot
  source:
    persistentVolumeClaimName: document-pvc
```

### 欄位說明

| 欄位 | 用途 |
|---------------------------|----------------|
| kind: VolumeSnapshot | 儲存快照資源 |
| volumeSnapshotClassName | 快照配置方案 |
| persistentVolumeClaimName | 快照來源 PVC |

**部署：**

```bash
kubectl apply -f document-snapshot.yaml
```

**查看：**

```bash
kubectl get volumesnapshot -n rag
```

**假設輸出：**

```text
NAME                         READYTOUSE
document-snapshot-20261214   true
document-snapshot-20261215   true
document-snapshot-20261216   true
```

**READYTOUSE：**

表示 Snapshot 是否已準備好供還原使用。

### VolumeSnapshot 與 VolumeSnapshotContent

**VolumeSnapshot：**

Namespace 層級的快照資源。

**VolumeSnapshotContent：**

Cluster 層級的快照資源， 代表實際底層儲存 Snapshot。

**VolumeSnapshotClass：**

Cluster 層級的快照配置方案。

**簡化關係：**

```text
VolumeSnapshot
↓ VolumeSnapshotContent
↓ 底層 Storage Snapshot
```

**與之前學過的概念有些相似：**

```text
PVC
↓ PV
↓ 底層 Storage
```

但是兩者用途不同。

**PVC / PV：**

提供可使用的持久化儲存。

**VolumeSnapshot / VolumeSnapshotContent：**

管理特定時間點的儲存快照。

### StorageClass 與 VolumeSnapshotClass

**StorageClass：**

定義如何配置持久化儲存。

**VolumeSnapshotClass：**

定義如何配置或管理儲存快照。

兩者不是相同資源。

**注意：**

fast-storage 和 fast-snapshot 都是本題假設的名稱。

不是 Kubernetes 保證存在的內建資源。

<a id="s29"></a>

## 額外問題 11：如何從 VolumeSnapshot 還原 PVC？

**假設目前存在：**

document-pvc

**儲存內容：**

12 月 16 日的資料。

**現在希望還原至：**

document-snapshot-20261215

可以建立一個新的 PVC。

**完整 YAML：**

```yaml
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: document-restore-pvc
  namespace: rag
spec:
  storageClassName: fast-storage
  dataSource:
    name: document-snapshot-20261215
    kind: VolumeSnapshot
    apiGroup: snapshot.storage.k8s.io
  accessModes:
    - ReadWriteOnce
  resources:
    requests:
      storage: 50Gi
```

### dataSource 的用途

```yaml
dataSource:
  name: document-snapshot-20261215
  kind: VolumeSnapshot
  apiGroup: snapshot.storage.k8s.io
```

**代表：**

建立新的 PVC 時， 使用指定的 VolumeSnapshot 作為資料來源。

而不是建立一個完全空白的 Volume。

**完整關係：**

```text
VolumeSnapshot：document-snapshot-20261215
↓ CSI Driver 配置還原後的儲存
↓ 建立 PV
↓ PVC：document-restore-pvc
↓ Pod 掛載使用
```

### 部署還原 PVC

```bash
kubectl apply -f document-restore-pvc.yaml
```

**查看：**

```bash
kubectl get pvc -n rag
```

**假設輸出：**

```text
NAME                   STATUS   CAPACITY
document-pvc           Bound    50Gi
document-restore-pvc   Bound    50Gi
```

**前提：**

- Snapshot 已 ReadyToUse。
- CSI Driver 支援 Snapshot Restore。
- StorageClass 與底層儲存相容。
- 還原 PVC 容量符合 Snapshot 要求。
- Cluster 有足夠儲存資源。

### Deployment 如何切換至還原後的 PVC？

**原本：**

```yaml
volumes:
  - name: document-data
    persistentVolumeClaim:
      claimName: document-pvc
```

**修改後：**

```yaml
volumes:
  - name: document-data
    persistentVolumeClaim:
      claimName: document-restore-pvc
```

**完整關係：**

**還原前：**

```text
Deployment
↓ Pod
↓ document-pvc
↓ 12/16 的資料
```

**還原後：**

```text
Deployment
↓ Pod
↓ document-restore-pvc
↓ 12/15 的資料
```

原本的 document-pvc 可以繼續保留。

不需要直接刪除或覆蓋原始資料。

### 正式環境還原注意事項

不要未確認資料內容， 就直接將正式服務切換至還原後的 PVC。

**建議流程：**

1. 保留原本 PVC。
2. 從 Snapshot 建立新的 PVC。
3. 使用測試 Pod 或隔離環境檢查資料。
4. 確認應用程式版本與資料格式相容。
5. 停止或協調原本應用程式的寫入。
6. 切換至新的 PVC。
7. 驗證服務及資料一致性。
8. 根據保留政策處理原本 PVC。

**注意：**

如果使用 StatefulSet 的 volumeClaimTemplates， PVC 還原及重新關聯方式會有所不同。

不能直接假設修改 Deployment 的 claimName 就適用於所有 StatefulSet。

<a id="s30"></a>

## 額外問題 12：應用程式如何自行建立檔案版本？

假設 RAG 系統允許使用者上傳 PDF， 並且更新同一份文件。

**第一版：**

/documents/manual/v1/manual.pdf

**第二版：**

/documents/manual/v2/manual.pdf

**第三版：**

/documents/manual/v3/manual.pdf

這三份檔案可以同時存在 PVC 內。

PostgreSQL 則記錄版本資訊。

| document_id | version | file_path | current |
|-------------|---------|---------------------------------|---------|
| 001 | 1 | /documents/manual/v1/manual.pdf | false |
| 001 | 2 | /documents/manual/v2/manual.pdf | false |
| 001 | 3 | /documents/manual/v3/manual.pdf | true |

如果使用者希望還原至第二版。

不需要還原整個 PVC。

只需要修改應用程式的目前版本指向。

**例如：**

Version 1：current=false

Version 2：current=true

Version 3：current=false

FastAPI 之後便可以讀取第二版 PDF。

### RAG 文件版本控制

**除了 PDF 本身， 也需要考慮其對應的：**

- 文件 Metadata。
- Chunk。
- Embedding。
- Vector DB Point。
- Chunk 與來源文件的關係。
- Embedding Model Version。

**例如：**

```text
Document Version 1
↓ Chunk Version 1
↓ Embedding Version 1
```

```text
Document Version 2
↓ Chunk Version 2
↓ Embedding Version 2
```

```text
Document Version 3
↓ Chunk Version 3
↓ Embedding Version 3
```

如果將文件回到 Version 2， 需要確保 RAG 查詢使用相符的 Chunk 與 Embedding。

如果未保存該版本的向量， 可能需要重新進行 Chunking 及 Embedding。

不能只將 PDF 還原至 Version 2， 卻讓 Vector DB 繼續使用 Version 3 的資料。

這是應用程式層級的版本管理。

並不是 Kubernetes PVC 自動提供的功能。

<a id="s31"></a>

## 額外問題 13：PostgreSQL 的資料如何還原？

PostgreSQL 與一般 PDF 檔案不同。

**資料庫可能持續進行：**

- INSERT。
- UPDATE。
- DELETE。
- Transaction。
- Index 更新。
- WAL 寫入。

**因此不能直接假設：**

複製正在執行的 PostgreSQL 資料目錄， 就一定能取得可用的資料庫備份。

需要使用具備資料一致性保證的備份方式。

### 常見 PostgreSQL 備份方式

| 方法 | 用途 |
|---------------------|----------------------|
| pg_dump | 邏輯資料庫備份 |
| pg_restore | 還原相容格式的備份 |
| psql | 還原純 SQL 格式備份 |
| pg_basebackup | 實體基礎備份 |
| VolumeSnapshot | 符合一致性要求的快照 |
| Base Backup + WAL | 支援時間點復原 |

### 1. pg_dump

**例如：**

```bash
pg_dump -h postgres-service -U rag_user -d ragdb -Fc -f /backup/ragdb.dump
```

**代表：**

備份 ragdb 資料庫。

備份格式使用 PostgreSQL Custom Format。

需要正確的資料庫認證及連線設定。

### 2. pg_restore

**例如將備份還原至已建立的測試資料庫：**

```bash
pg_restore -h postgres-service -U rag_user -d ragdb_restore /backup/ragdb.dump
```

**前提：**

目標資料庫已準備好。

資料庫版本、權限、Extension 等條件相容。

正式環境不要未驗證備份， 就直接覆蓋現有資料庫。

**注意：**

pg_dump 的純 SQL 格式通常使用 psql 還原。

不是所有備份格式都使用 pg_restore。

<a id="s32"></a>

## 額外問題 14：PostgreSQL PITR 是什麼？

**PITR：**

Point-in-Time Recovery。

時間點復原。

**可以理解為：**

將資料庫還原至指定的歷史時間點。

**假設：**

**凌晨 03:00：**

建立 Base Backup。

**上午 09:00：**

新增 100 筆資料。

**中午 12:00：**

新增 200 筆資料。

**下午 14:00：**

使用者誤刪資料。

**如果只還原凌晨 03:00 的備份：**

09:00 與 12:00 新增的資料 也可能無法保留。

**如果已配置 PITR：**

就有機會還原至下午 13:59。

### PITR 運作原理

**Base Backup：**

某個時間點的資料庫基礎備份。

**WAL：**

Write-Ahead Log。

記錄資料庫復原所需的變更資訊。

**還原流程：**

```text
凌晨 03:00 Base Backup
↓ 還原資料庫基礎狀態
↓ 重播後續 WAL
↓ 恢復上午 09:00 的變更
↓ 恢復中午 12:00 的變更
↓ 持續重播至目標時間 13:59
↓ 停止復原於指定時間點
```

如此就可能避免重播下午 14:00 的誤刪操作。

**前提：**

- 已正確配置 Base Backup。
- 已啟用並保存必要 WAL Archive。
- 所需 WAL 完整且可以取得。
- 還原目標及相關配置正確。
- 備份及還原流程已驗證。

**注意：**

PITR 會將資料庫恢復至目標時間的狀態。

目標時間之後的其他正常交易 也可能不在還原後的資料庫裡。

因此應先在獨立環境完成復原及驗證， 再決定如何切換或合併需要的資料。

### 與 VolumeSnapshot 的差異

**VolumeSnapshot：**

保存特定快照時間點的儲存狀態。

**PITR：**

搭配 Base Backup 與 WAL， 可以復原到符合條件的指定時間點。

**例如：**

**每日 Snapshot：**

03:00。

**PITR：**

有完整 WAL 的情況下， 可能還原至 13:59。

資料庫的 VolumeSnapshot 也需要符合資料一致性及復原要求。

<a id="s33"></a>

## 額外問題 15：Persistence、Replication、Backup、Versioning

這四種功能很容易混淆。

### 1. Persistence（持久化）

**解決問題：**

Pod 被刪除重建後，資料仍然存在。

**例如：**

```text
PostgreSQL Pod
↓ PVC
↓ PV
```

刪除 Pod 後， 仍然可以重新掛載原本資料。

但不代表有歷史版本。

### 2. Replication（複寫）

**解決問題：**

不同儲存或資料庫實例， 可以同步資料。

**例如：**

```text
Primary PostgreSQL
    ├── Standby PostgreSQL 1
    └── Standby PostgreSQL 2
```

**但是：**

如果 Primary 誤刪資料， 刪除操作也可能被同步到 Standby。

因此 Replication 不等於 Backup。

### 3. Backup（備份）

**解決問題：**

當資料遺失、損毀或被誤刪時， 可以使用之前保存的備份進行復原。

**例如：**

每日備份 每週備份 每月備份

備份應考慮獨立的儲存及故障域。

不能只依賴同一顆硬碟上的複本。

### 4. Versioning（版本控制）

**解決問題：**

可以選擇不同的歷史資料版本。

**例如：**

manual-v1.pdf manual-v2.pdf manual-v3.pdf

由應用程式或儲存版本管理功能 保存不同版本。

### 完整比較

| 功能 | 解決的問題 |
|--------------|----------------------------|
| Persistence | Pod 重建後資料還在 |
| Replication | 多個實例同步資料 |
| Backup | 資料遺失後可以復原 |
| Versioning | 可以查看不同的歷史版本 |
| Snapshot | 保存某個時間點的儲存狀態 |
| PITR | 復原至符合條件的指定時間點 |

Snapshot 也不能完全取代獨立備份。

如果 Snapshot 和原始資料 都依賴同一套故障的儲存系統， 可能同時失去原始資料及 Snapshot。

<a id="s34"></a>

## 額外問題 16：各種資源的版本如何建立與還原？

| 還原對象 | 版本建立方式 | 還原方式 |
|----------------|---------------------------|------------------|
| Python 原始碼 | Git Commit | Git |
| Docker Image | Image Build、Tag、Digest | 使用舊 Image |
| Deployment | Pod Template、ReplicaSet | rollout undo |
| ConfigMap | 保存 YAML 歷史版本 | kubectl apply |
| Secret | 安全版本管理或備份 | 還原並套用設定 |
| PVC 檔案 | Backup、VolumeSnapshot | Restore |
| PostgreSQL | Database Backup、WAL | Restore、PITR |
| RAG PDF 文件 | 應用程式版本控制 | 選擇歷史文件版本 |
| Vector DB | 備份、快照或文件重建機制 | 還原或重建向量 |

**注意：**

Docker Image Tag 可以被重新指定。

如果希望確保部署及回滾時取得完全相同的 Image， 正式環境可以使用不可變更的 Image Tag 策略， 或固定 Image Digest。

**核心觀念：**

Kubernetes 不具有一個通用 Rollback 指令， 可以將所有資源和資料同時回到過去。

每一種資料都需要對應的版本管理 或備份復原機制。

<a id="s35"></a>

## 十四、本題曾經犯過的錯誤

### 錯誤 1：初始化超時使用 livenessProbe

**原本回答：**

**應用程式初始化超時，需要重啟：**

livenessProbe

**正確：**

startupProbe

因為問題發生於啟動階段， 不是已經完成初始化後的正常運作階段。

### 錯誤 2：maxUnavailable 百分比計算

**原本回答：**

```yaml
replicas: 3
maxUnavailable: 25%
```

Available 下限為 2。

**正確：**

3 × 25% = 0.75

**無條件捨去：**

0

**Available 下限：**

3 - 0 = 3

### 錯誤 3：maxSurge 計算

**原本回答：**

```yaml
replicas: 10
maxSurge: 30%
```

Pod 上限為 14。

**正確：**

10 × 30% = 3

10 + 3 = 13

### 錯誤 4：GPU 不足時認為 Pod 已 Running

**原本回答：**

Running、Not Ready

**正確：**

Pending

**前提：**

Pod 已正式申請 GPU 資源， 但 Scheduler 找不到具有足夠 GPU 的 Node。

如果已經取得 GPU， 但是模型尚未完成載入，

才可能是 Running、Not Ready。

### 錯誤 5：PostgreSQL 故障使用 livenessProbe

**原本回答：**

livenessProbe

**正確：**

readinessProbe

因為 FastAPI 本身正常。

重啟 FastAPI 無法修好 PostgreSQL。

### 錯誤 6：Rollback 後認為 LOG_LEVEL 會變回 INFO

**原本回答：**

INFO

**正確：**

DEBUG

因為 Rollback 只還原歷史 Pod Template。

不會還原獨立 ConfigMap 的內容。

### 錯誤 7：不知道如何同時還原 ConfigMap

**正確方式：**

另外將 ConfigMap 修改回原本設定。

如果已經完成 Rollback， 則再重新部署使用 envFrom 的 Pod。

```bash
kubectl apply -f configmap.yaml
```

```bash
kubectl rollout restart deployment/fastapi -n rag
```

### 錯誤 8：查看 Node 時沒有使用 -o wide

**錯誤：**

```bash
kubectl get pods -n rag
```

**正確：**

```bash
kubectl get pods -n rag -o wide
```

### 錯誤 9：kubectl set image 使用 -c

**錯誤：**

```bash
kubectl set image deployment/fastapi -c fastapi -n rag CONTAINER_NAME=rag-fastapi:v3
```

**正確：**

```bash
kubectl set image deployment/fastapi fastapi=rag-fastapi:v3 -n rag
```

<a id="s36"></a>

## 十五、針對性補考題目與正確答案

原本安排 20 分的針對性補考。

但後續已重新提交完整原考卷， 並修正錯誤至 100 分。

因此不需要另外完成補考。

以下保留補考題目作為複習。

### 補考 A：Probe 選擇（3 分）

| 情境 | 正確答案 |
|------------------------------|----------------|
| vLLM 初始化超過允許時間 | startupProbe |
| FastAPI 正常但必要 DB 故障 | readinessProbe |
| 初始化完成後 FastAPI 卡死 | livenessProbe |

### 補考 B：RollingUpdate 計算（4 分）

| replicas | maxSurge | maxUnavailable | 目標上限 | Available 下限 |
|----------|----------|----------------|----------|----------------|
| 3 | 25% | 25% | 4 | 3 |
| 5 | 30% | 30% | 7 | 4 |
| 7 | 25% | 25% | 9 | 6 |
| 10 | 30% | 20% | 13 | 8 |

### 補考 C：GPU 資源（3 分）

**Q1：**

GPU 不足，Scheduler 無法排程。

**答案：**

Pending。

**Q2：**

已取得 GPU，正在載入模型但尚未就緒。

**答案：**

可能 Running、Not Ready。

**Q3：**

不要額外建立第四個期望副本， 並允許先移除一個舊 Pod。

**答案：**

```yaml
maxSurge: 0
maxUnavailable: 1
```

### 補考 D：Rollback 與 ConfigMap（5 分）

**原始版本：**

```yaml
Image: rag-fastapi:v1
LOG_LEVEL: INFO
```

**更新後：**

```yaml
Image: rag-fastapi:v2
LOG_LEVEL: DEBUG
```

執行 Rollback。

**Q1：**

Image？

**答案：**

rag-fastapi:v1

**Q2：**

LOG_LEVEL？

**答案：**

DEBUG

**Q3：**

Rollback 還原哪個 YAML 區塊？

**答案：**

spec.template

**Q4：**

是否還原 ConfigMap 實際內容？

**答案：**

不會。

**Q5：**

已完成 Rollback， 如何將 LOG_LEVEL 恢復為 INFO？

**答案：**

修改 ConfigMap，再重新部署使用 envFrom 的 Pod。

### 補考 E：kubectl（3 分）

**查看所有 Pod、Pod IP、Node：**

```bash
kubectl get pods -n rag -o wide
```

**更新 Image：**

```bash
kubectl set image deployment/fastapi fastapi=rag-fastapi:v3 -n rag
```

**查看更新進度：**

```bash
kubectl rollout status deployment/fastapi -n rag
```

### 補考 F：整合觀念（2 分）

**Q：**

FastAPI 本身正常， 但必要的 PostgreSQL 發生故障。

如果將 PostgreSQL 連線檢查 放進 livenessProbe， 可能造成什麼問題？

**答案：**

FastAPI 可能因 livenessProbe 持續失敗而反覆重啟。

但是重啟 FastAPI 無法修好 PostgreSQL。

應考慮使用 readinessProbe 暫停流量， 等待必要依賴恢復。

<a id="s37"></a>

## 十六、完整 kubectl 指令整理

```bash
# 查看 Deployment
kubectl get deployments -n rag
```

```bash
# 查看 Pod
kubectl get pods -n rag
```

```bash
# 查看 Pod IP 與所在 Node
kubectl get pods -n rag -o wide
```

```bash
# 持續觀察 Pod
kubectl get pods -n rag -w
```

```bash
# 查看 ReplicaSet
kubectl get rs -n rag
```

```bash
# 查看指定 Deployment
kubectl describe deployment fastapi -n rag
```

```bash
# 查看 Deployment 完整 YAML
kubectl get deployment fastapi -n rag -o yaml
```

```bash
# 查看 Pod 詳細資訊
kubectl describe pod fastapi-abc -n rag
```

```bash
# 查看 Pod Logs
kubectl logs fastapi-abc -n rag
```

```bash
# 查看指定 Container Logs
kubectl logs fastapi-abc -c fastapi -n rag
```

```bash
# 查看前一次 Container Logs
kubectl logs fastapi-abc -c fastapi -n rag --previous
```

```bash
# 持續查看 Logs
kubectl logs fastapi-abc -c fastapi -n rag -f
```

```bash
# 查看 Namespace Events
kubectl get events -n rag
```

```bash
# 查看 Service
kubectl get svc -n rag
```

```bash
# 查看 Service EndpointSlice
kubectl get endpointslices -n rag \
  -l kubernetes.io/service-name=fastapi-service
```

```bash
# 更新 Container Image
kubectl set image deployment/fastapi \
  fastapi=rag-fastapi:v3 \
  -n rag
```

```bash
# 查看 Rollout 進度
kubectl rollout status deployment/fastapi -n rag
```

```bash
# 查看 Rollout 歷史
kubectl rollout history deployment/fastapi -n rag
```

```bash
# 查看指定 Revision
kubectl rollout history deployment/fastapi \
  --revision=1 \
  -n rag
```

```bash
# 回到上一個 Revision
kubectl rollout undo deployment/fastapi -n rag
```

```bash
# 回到指定 Revision
kubectl rollout undo deployment/fastapi \
  --to-revision=1 \
  -n rag
```

```bash
# 使用目前設定重新部署
kubectl rollout restart deployment/fastapi -n rag
```

```bash
# 暫停 Deployment Rollout
kubectl rollout pause deployment/fastapi -n rag
```

```bash
# 恢復 Deployment Rollout
kubectl rollout resume deployment/fastapi -n rag
```

```bash
# 查看 ConfigMap
kubectl get configmap -n rag
```

```bash
# 套用 ConfigMap
kubectl apply -f configmap.yaml
```

```bash
# 驗證 Container 環境變數
kubectl exec deployment/fastapi -n rag -- printenv LOG_LEVEL
```

```bash
# 查看 PVC
kubectl get pvc -n rag
```

```bash
# 查看 PV
kubectl get pv
```

```bash
# 查看 StorageClass
kubectl get sc
```

```bash
# 查看 VolumeSnapshot
kubectl get volumesnapshot -n rag
```

```bash
# 查看 VolumeSnapshot 詳細資訊
kubectl describe volumesnapshot document-snapshot-20261215 -n rag
```

```bash
# 查看 VolumeSnapshotClass
kubectl get volumesnapshotclass
```

```bash
# 查看 VolumeSnapshotContent
kubectl get volumesnapshotcontent
```

```bash
# 建立 Snapshot
kubectl apply -f document-snapshot.yaml
```

```bash
# 從 Snapshot 建立還原 PVC
kubectl apply -f document-restore-pvc.yaml
```

**注意：**

VolumeSnapshot 相關指令需要 Cluster 已安裝對應 CRD 及相關元件。

否則 Kubernetes 不一定認得這些 Resource。

正式環境操作 Rollback、Restart、 PVC 切換或資料庫還原時， 都應先確認服務及資料影響範圍。

<a id="s38"></a>

## 十七、故障排查流程

### 情境一：Pod Pending

```bash
kubectl get pods -n rag -o wide
```

```bash
kubectl describe pod POD_NAME -n rag
```

```bash
kubectl get events -n rag
```

```bash
kubectl get pvc -n rag
```

```bash
kubectl get nodes
```

**檢查：**

- CPU 是否不足。
- Memory 是否不足。
- GPU 是否不足。
- PVC 是否 Bound。
- NodeSelector 是否正確。
- Taints / Tolerations。
- 排程限制。

### 情境二：Pod Running，但是 Not Ready

```bash
kubectl describe pod POD_NAME -n rag
```

```bash
kubectl logs POD_NAME -n rag
```

```bash
kubectl get endpointslices -n rag
```

**檢查：**

- startupProbe 是否成功。
- readinessProbe 是否失敗。
- HTTP Path 是否正確。
- Port 是否正確。
- timeoutSeconds 是否太短。
- 外部必要依賴是否正常。
- 應用程式是否完成初始化。

### 情境三：Container 持續重啟

```bash
kubectl describe pod POD_NAME -n rag
```

```bash
kubectl logs POD_NAME -n rag
```

```bash
kubectl logs POD_NAME -n rag --previous
```

**檢查：**

- Python 程式是否發生例外。
- startupProbe 容許時間是否不足。
- livenessProbe 是否誤判。
- 是否發生 OOMKilled。
- Container Exit Code。
- ConfigMap、Secret 是否正確。
- 應用程式啟動指令是否正確。

### 情境四：RollingUpdate 卡住

```bash
kubectl rollout status deployment/fastapi -n rag
```

```bash
kubectl get rs -n rag
```

```bash
kubectl get pods -n rag -o wide
```

```bash
kubectl describe deployment fastapi -n rag
```

```bash
kubectl describe pod NEW_POD_NAME -n rag
```

**檢查：**

- 新 Pod 是否 Pending。
- 新 Pod 是否 Not Ready。
- Image 是否可以下載。
- GPU 資源是否不足。
- maxSurge 是否需要額外資源。
- maxUnavailable 是否允許舊 Pod 先被移除。
- Probe 是否正確。
- 新版應用程式是否有 Bug。

### 情境五：更新後出現 Bug

**查看歷史版本：**

```bash
kubectl rollout history deployment/fastapi -n rag
```

確認需要還原的 Revision。

**檢查：**

- 舊 Image 是否仍然可取得。
- ConfigMap 是否有變更。
- Secret 是否有變更。
- Database Schema 是否相容。
- PVC 資料格式是否相容。

確認後進行 Rollback。

```bash
kubectl rollout undo deployment/fastapi -n rag
```

**查看狀態：**

```bash
kubectl rollout status deployment/fastapi -n rag
```

必要時另行還原設定或資料。

<a id="s39"></a>

## 十八、未來實際 Cluster 驗證流程

目前尚未進行實際部署。

以下是未來可以執行的驗證內容。

### 測試一：startupProbe

建立一個需要延遲初始化的 FastAPI。

例如需要 30 秒完成初始化。

**配置：**

```yaml
startupProbe:
  httpGet:
    path: /startup
    port: 8000
  periodSeconds: 5
  failureThreshold: 24
```

**觀察：**

```bash
kubectl get pods -n rag -w
```

```bash
kubectl describe pod POD_NAME -n rag
```

**預期：**

初始化期間不會因 livenessProbe 提早檢查而反覆重啟。

初始化完成後， 另外兩種 Probe 開始執行。

### 測試二：readinessProbe

建立三個 FastAPI Pod。

使用 Service 對外提供 Cluster 內部存取。

讓其中一個 Pod 的 /ready 回傳 503。

**觀察：**

```bash
kubectl get pods -n rag
```

```bash
kubectl get endpointslices -n rag \
  -l kubernetes.io/service-name=fastapi-service
```

**預期：**

該 Pod 變為 Not Ready。

一般 Service 不再將新流量分配給該 Pod。

其他正常 Pod 繼續提供服務。

再讓該 Pod 的 /ready 恢復 200。

**預期：**

重新成為 Ready。

重新加入一般 Service 可用後端。

### 測試三：livenessProbe

在測試程式中模擬不可恢復的健康檢查失敗。

**觀察：**

```bash
kubectl get pods -n rag
```

```bash
kubectl describe pod POD_NAME -n rag
```

```bash
kubectl logs POD_NAME -n rag --previous
```

**預期：**

達到失敗門檻後 Container 重啟。

RESTARTS 計數可能增加。

通常 Pod 本身的身分仍然不變。

### 測試四：RollingUpdate

**原本 Image：**

rag-fastapi:v1

**設定：**

```yaml
replicas: 3
strategy:
  type: RollingUpdate
  rollingUpdate:
    maxSurge: 1
    maxUnavailable: 0
```

**更新：**

```bash
kubectl set image deployment/fastapi fastapi=rag-fastapi:v2 -n rag
```

**觀察：**

```bash
kubectl get pods -n rag -w
```

```bash
kubectl get rs -n rag
```

```bash
kubectl rollout status deployment/fastapi -n rag
```

**預期：**

新版 ReplicaSet 逐步增加 Pod。

舊版 ReplicaSet 逐步降低 Pod 數量。

新版 Pod 必須符合 Available 等更新條件。

### 測試五：Rollback

**查看歷史：**

```bash
kubectl rollout history deployment/fastapi -n rag
```

**回滾：**

```bash
kubectl rollout undo deployment/fastapi -n rag
```

**查看：**

```bash
kubectl rollout status deployment/fastapi -n rag
```

**預期：**

Deployment 回到上一個歷史 Pod Template。

**另外確認：**

ConfigMap 內容並沒有因此自動還原。

### 測試六：VolumeSnapshot Restore

**測試前提：**

Cluster 已具有支援 Snapshot 的 CSI Driver。

1. 建立測試 PVC。
2. 寫入 a.txt、b.txt。
3. 建立 Snapshot。
4. 等待 Snapshot ReadyToUse。
5. 再寫入 c.txt。
6. 從 Snapshot 建立新的 PVC。
7. 使用測試 Pod 掛載新的 PVC。
8. 查看還原後的檔案。

**預期：**

**原本 PVC：**

a.txt b.txt c.txt

**還原 PVC：**

a.txt b.txt

**藉此理解：**

Snapshot 保存的是快照時間點的資料狀態。

而不是目前 PVC 的最新狀態。

<a id="s40"></a>

## 十九、RAG 系統的 Probe 設計方向

| 元件 | startupProbe | livenessProbe | readinessProbe |
|---------------|--------------|---------------|----------------|
| Frontend | 視需求 | 建議評估 | 建議評估 |
| FastAPI | 視需求 | 建議評估 | 建議評估 |
| Embedding API | 載入模型時 | 建議評估 | 建議評估 |
| vLLM | 特別重要 | 建議評估 | 特別重要 |
| PostgreSQL | 視需求 | 謹慎設計 | 建議評估 |
| Vector DB | 視需求 | 謹慎設計 | 建議評估 |

### vLLM 健康檢查

**startupProbe：**

是否完成大型模型初始化。

**livenessProbe：**

推論服務是否發生需要重啟的故障。

**readinessProbe：**

是否可以正常接收推論請求。

**注意：**

實際 vLLM 健康檢查 Endpoint， 應根據使用版本及服務架構確認。

不能假設所有 /health 都會完整驗證模型、 推論結果與所有外部依賴。

### FastAPI 健康檢查

**startupProbe：**

必要資源是否完成初始化。

**livenessProbe：**

FastAPI 程式本身是否正常。

**readinessProbe：**

FastAPI 是否可以提供所需的 RAG 服務。

**可能需要檢查：**

- 必要的 PostgreSQL。
- 必要的 Vector DB。
- 必要的 Embedding Service。
- 必要的 vLLM Service。

但應根據業務需求決定 哪些依賴故障會讓整個 Pod Not Ready。

避免因非必要依賴故障， 導致所有 FastAPI Pod 都停止接收流量。

<a id="s41"></a>

## 二十、RAG 系統整合架構

```text
公司使用者
↓ Ingress / Gateway
↓ Frontend Service
↓ Frontend Deployment
↓ FastAPI Service
↓ FastAPI Deployment
```

```text
├── FastAPI Pod 1
    ├── FastAPI Pod 2
    └── FastAPI Pod 3
```

```text
每個 FastAPI Pod：
     ├── startupProbe
    ├── livenessProbe
    ├── readinessProbe
    ├── ConfigMap
    └── Secret
```

```text
FastAPI 呼叫：
     ├── Embedding Service
    │
```

↓

│

Embedding Deployment

```text
│      ├── startupProbe
    │      ├── livenessProbe
    │      └── readinessProbe
    │
    ├── vLLM Service
    │
```

↓

│

vLLM Deployment

```text
│      ├── GPU
    │      ├── startupProbe
    │      ├── livenessProbe
    │      ├── readinessProbe
    │      └── RollingUpdate Strategy
    │
    ├── Vector DB Service
    │
```

↓

│

Vector DB StatefulSet

```text
│
↓
│
```

PVC / PV

```text
│
    └── PostgreSQL Service
```

↓

```text
PostgreSQL StatefulSet
↓
PVC / PV
```

**其他背景工作：**

```text
Document Processing Job
↓ PDF / Chunking / Embedding
```

```text
Backup CronJob
↓ Backup Job
↓ 備份資料庫及文件
```

```text
GPU Monitor DaemonSet
↓ 每台符合條件的 GPU Node
```

```text
資料保護：
     ├── Backup
    ├── VolumeSnapshot
    ├── PostgreSQL PITR
    └── Application Versioning
```

**注意：**

以上是邏輯架構示意。

ConfigMap、Secret、Probe、PVC、PV 不是一般 HTTP Request 的轉發路徑。

<a id="s42"></a>

## 二十一、本題核心觀念總整理

1. Container Running 不等於 Pod Ready。
2. Probe 用於檢查應用程式的健康狀態。
3. startupProbe 負責檢查是否完成啟動。
4. livenessProbe 負責檢查是否正常存活。
5. readinessProbe 負責檢查是否可以提供服務。
6. startupProbe 成功前，

另外兩種 Probe 不會開始檢查。

7. startupProbe 每次 Container 啟動後，

只需要成功一次。

8. startupProbe 不需要等滿全部容許時間。
9. livenessProbe 與 readinessProbe 可以各自執行。
10. readinessProbe 失敗不會直接重啟 Container。
11. livenessProbe 達到失敗門檻後， Kubelet 會終止 Container 並依重啟策略處理。
12. startupProbe 達到失敗門檻後， 也會依重啟策略處理 Container。
13. Probe 屬於 Container 層級。
14. Probe 與 image、ports、envFrom、 volumeMounts 位於同一層。
15. HTTP Probe 預設直接檢查 Pod IP。
16. HTTP Probe 不需要經過 Service。
17. HTTP 200～399 一般屬於成功狀態碼範圍。
18. TCP Probe 檢查能否建立 TCP 連線。
19. Exec Probe 使用指令 Exit Code 判斷結果。
20. TCP 連線成功不代表所有業務功能正常。
21. initialDelaySeconds 是開始檢查前的等待時間。
22. periodSeconds 是檢查間隔。
23. timeoutSeconds 是單次檢查逾時限制。
24. failureThreshold 是連續失敗門檻。
25. successThreshold 是失敗後的連續成功門檻。
26. startupProbe 與 livenessProbe 的 successThreshold 必須為 1。
27. startupProbe 名目容許時間可以使用 periodSeconds × failureThreshold 估算。
28. readinessProbe 失敗會影響 Pod Ready 狀態。
29. EndpointSlice 會反映端點就緒資訊。
30. 一般 Service 避開未就緒的後端。
31. readinessProbe 不是防火牆。
32. readinessProbe 恢復後，不需要刪除 Pod 才能重新成為可用後端。
33. 外部必要依賴故障通常適合由 readiness 反映。
34. 不應讓不必要的 livenessProbe 失敗 造成應用程式反覆重啟。
35. RollingUpdate 是新舊版本逐步交接。
36. Recreate 是先停止舊版本再建立新版本。
37. RollingUpdate 能降低中斷風險， 但不是絕對不中斷保證。
38. maxSurge 定義更新期間額外 Pod 數量。
39. maxUnavailable 定義更新期間允許的不可用數量。
40. maxSurge 百分比無條件進位。
41. maxUnavailable 百分比無條件捨去。
42. Pod 目標上限等於 replicas + maxSurge。
43. Available 下限等於 replicas - maxUnavailable。
44. 實際 Pod 數量可能受到 Terminating Pod 影響。
45. RollingUpdate 新 Pod Not Ready 時， 更新可能停滯。
46. RollingUpdate 期間新舊版本可能同時接收流量。
47. GPU 不足可能導致 Pod Pending。
48. 已取得 GPU 但模型未載入完成， Pod 可能 Running、Not Ready。
49. GPU 沒有額外容量時， 可以考慮 maxSurge: 0、maxUnavailable: 1。
50. 上述策略可能降低更新期間的推論容量。
51. DaemonSet 沒有 replicas 欄位。
52. Deployment 更新透過新舊 ReplicaSet 進行。
53. kubectl set image 可以修改 Container Image。
54. kubectl rollout status 可以查看更新進度。
55. kubectl rollout history 可以查看歷史 Revision。
56. kubectl rollout undo 可以回滾歷史 Pod Template。
57. kubectl rollout restart 使用目前設定重新部署。
58. kubectl set image 使用 ContainerName=Image。
59. kubectl get pods -o wide 可以查看所在 Node。
60. kubectl logs --previous 可以查看前一次 Container 實例的 Logs。
61. Rollback 主要還原 spec.template。
62. Rollback 不會自動還原 Deployment replicas。
63. Rollback 不會自動還原 Deployment strategy。
64. Rollback 不會自動還原 ConfigMap 實際內容。
65. Rollback 不會自動還原 Secret 實際內容。
66. Rollback 不會自動還原 PostgreSQL 實際資料。
67. Rollback 不會自動還原 PVC 檔案。
68. envFrom 不會自動更新既有 Container 環境變數。
69. ConfigMap 還原後可能需要 rollout restart。
70. PVC 本身沒有內建檔案版本控制功能。
71. PVC 的歷史資料需要透過 Backup、 Snapshot 或應用程式版本控制保存。
72. Backup 可以保存不同日期的資料副本。
73. VolumeSnapshot 可以保存特定時間點的儲存狀態。
74. Snapshot 的底層實作由 Storage System 決定。
75. VolumeSnapshot 需要對應 CSI Driver 及相關元件。
76. 可以使用 PVC dataSource 從 Snapshot 還原資料。
77. Snapshot Restore 通常建立新的 PVC。
78. 正式還原前應先驗證資料並協調應用程式寫入。
79. StatefulSet 的 PVC 還原流程可能與 Deployment 不同。
80. 應用程式可以自行保存不同 PDF 版本。
81. RAG 文件版本應與 Chunk、Embedding 版本一致。
82. PostgreSQL 備份需要考慮資料一致性。
83. pg_dump 可以進行邏輯備份。
84. pg_restore 可以還原相容格式的資料庫備份。
85. Base Backup + WAL 可以支援 PostgreSQL PITR。
86. PITR 需要事先配置必要的備份及 WAL 保存機制。
87. Persistence 不等於 Backup。
88. Replication 不等於 Backup。
89. Snapshot 不應完全取代獨立備份。
90. 應用程式回滾、設定還原與資料復原， 是不同層級的操作。

<a id="s43"></a>

## 二十二、最簡單的生活化記憶表

| 元件或欄位 | 小學生版理解 |
|------------------|--------------------------------|
| startupProbe | 起床了嗎？ |
| livenessProbe | 還活著嗎？ |
| readinessProbe | 可以接客人了嗎？ |
| HTTP Probe | 打電話確認是否正常 |
| TCP Probe | 確認電話能不能接通 |
| Exec Probe | 親自進去檢查 |
| periodSeconds | 多久檢查一次 |
| timeoutSeconds | 每次最多等待多久 |
| failureThreshold | 連續失敗幾次才處理 |
| successThreshold | 連續成功幾次才恢復 |
| Running | 員工已經開始上班 |
| Ready | 員工可以開始接客人 |
| Pending | 還沒有準備好工作位置 |
| Available | 員工已符合可工作的時間及條件 |
| RollingUpdate | 新舊員工逐步交接 |
| Recreate | 舊員工離開，再讓新員工上班 |
| maxSurge | 可以額外增加幾位員工 |
| maxUnavailable | 允許幾位員工暫時無法工作 |
| Rollback | 回到之前的部署規格 |
| rollout restart | 按照目前規格重新安排員工 |
| PVC | 長期使用的倉庫申請單 |
| PV | 分配給你的倉庫資源 |
| Backup | 將重要資料另外保存 |
| Snapshot | 保存倉庫某個時間點的狀態 |
| Versioning | 保留不同版本的文件 |
| Replication | 將資料變更同步到其他地方 |
| PITR | 將資料庫恢復至指定歷史時間點 |

**最簡單的 Probe 記憶方式：**

**startupProbe：**

起床太久就重新叫你。

**livenessProbe：**

工作中掛掉就重新開始。

**readinessProbe：**

不能接客就暫停安排客人。

**最簡單的版本管理記憶方式：**

**Rollback：**

還原應用程式部署規格。

**Backup / Snapshot：**

還原儲存資料。

**Versioning：**

選擇特定歷史版本。

<a id="s44"></a>

## 二十三、最終評分

| 考核項目 | 滿分 | 第一次 | 最終得分 |
|-----------------------------------|------|--------|----------|
| A. Probe 觀念判斷 | 20 | 18 | 20 |
| B. FastAPI Probe 與 Deployment | 30 | 30 | 30 |
| C. RollingUpdate 與 GPU 資源判斷 | 25 | 21 | 25 |
| D. 故障排查 | 15 | 11 | 15 |
| E. kubectl 操作 | 10 | 8 | 10 |
| 總分 | 100 | 88 | 100 |

**第一次：**

88 分。

**第二次：**

100 分。

**最終結果：**

正式通過。

不需要補考。

**評分補充：**

GPU 更新策略題目只回答 maxUnavailable: 1， 已具備讓更新繼續進行的核心觀念，因此給分。

**完整建議仍然是：**

```yaml
maxSurge: 0
maxUnavailable: 1
```

ConfigMap 還原題目回答修改 ConfigMap， 已掌握獨立設定需要另外還原的觀念，因此給分。

實際使用 envFrom 時， 仍需確保 Container 重新取得設定。

**目前已完成：**

- Probe 核心觀念驗收。
- Probe YAML 撰寫驗收。
- RollingUpdate 策略驗收。
- GPU 更新資源判斷。
- Rollback 觀念驗收。
- ConfigMap 整合觀念。
- kubectl 指令驗收。
- 基礎故障排查驗收。

**尚未實際驗證：**

- Kubernetes Cluster 部署。
- FastAPI 健康檢查 API。
- Probe 觸發 Container 重啟。
- EndpointSlice 就緒狀態變化。
- RollingUpdate 流量中斷情況。
- GPU Server 更新行為。
- VolumeSnapshot 建立及還原。
- PostgreSQL Backup / Restore。
- PostgreSQL PITR。

本題 Image、StorageClass、VolumeSnapshotClass、 GPU Server 與相關程式均為教學假設。

以上驗收不代表已經通過正式環境測試。

<a id="s45"></a>

## 二十四、課程進度

第一階段：基礎元件理解

10 / 10 題

完成比例：100%

第二階段：YAML 與 kubectl

| 題目 | 主題 | 狀態 |
|------|--------------------------|--------------|
| 1 | YAML 基本結構 | 已完成 |
| 2 | Pod YAML 撰寫 | 已完成 |
| 3 | Deployment YAML 撰寫 | 已完成 |
| 4 | Labels 與 Selector | 已完成 99分 |
| 5 | Service YAML 撰寫 | 已完成 100分 |
| 6 | ConfigMap 與 Secret | 已完成 100分 |
| 7 | Storage 與 StatefulSet | 已完成 100分 |
| 8 | Job、CronJob、DaemonSet | 已完成 100分 |
| 9 | Probe 與部署更新機制 | 已完成 100分 |
| 10 | 完整 FastAPI 部署實戰 | 下一題 |
