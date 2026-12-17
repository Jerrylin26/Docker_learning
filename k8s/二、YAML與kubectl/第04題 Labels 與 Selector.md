# 第二階段｜第 4 題：Labels 與 Selector

> **最終得分** 99 / 100　｜　**學習狀態** 已通過

## 基礎觀念

- **Label**：物件所具有的標籤。
- **Selector**：選擇符合指定 Label 條件的物件。

Deployment 中三個重要的 Label 位置：

| 欄位 | 用途 |
| --- | --- |
| `metadata.labels` | Deployment 自己的標籤。|
| `spec.selector.matchLabels` | 定義 Deployment 的 Pod 選擇條件。|
| `spec.template.metadata.labels` | 定義未來建立的 Pod 具有哪些標籤。|

注意：

- Deployment 自己的 Label 不會自動複製到 Pod。
- Selector 的所有條件都必須被 Pod Template 滿足。
- Pod Template 可以具有 Selector 沒有要求的額外 Label。
- Deployment 建立後，`spec.selector` 不可修改。

## 情境 A：Labels 與 Selector 匹配規則（20 分）

假設 rag Namespace 中有以下六個 Pod：

| Pod | app | environment | version |
|-----|-----------|-------------|---------|
| A | fastapi | prod | v1 |
| B | fastapi | prod | v2 |
| C | fastapi | dev | v1 |
| D | embedding | prod | v1 |
| E | vllm | prod | v2 |
| F | vllm | dev | v1 |

### A-1. 以下 Selector 會選中哪些 Pod？

```yaml
matchLabels:
  app: fastapi
```

**答案**　A、B、C。

### A-2. 以下 Selector 會選中哪些 Pod？

```yaml
matchLabels:
  app: fastapi
  environment: prod
```

**答案**　A、B。

### A-3. 以下 Selector 會選中哪些 Pod？

```yaml
matchLabels:
  environment: prod
  version: v1
```

**答案**　A、D。

### A-4. 以下 Selector 會選中哪些 Pod？

```yaml
matchExpressions:
  - key: app
    operator: In
    values:
      - fastapi
      - embedding
```

**答案**　A、B、C、D。

### A-5. 以下 Selector 會選中哪些 Pod？

```yaml
matchLabels:
  environment: prod
matchExpressions:
  - key: version
    operator: NotIn
    values:
      - v1
```

**答案**　B、E。

**當 Selector 中有多個條件時，條件之間是 AND 還是 OR？**

**答案**　不同條件之間是 AND。但 In 運算子內的多個 values 具有 OR 的效果。

例如：

```yaml
matchLabels:
  environment: prod
matchExpressions:
  - key: app
    operator: In
    values:
      - fastapi
      - embedding
```

代表：

```text
environment = prod AND (app = fastapi OR app = embedding)
```

### 補充：matchExpressions 運算子

**In**　Label 的值屬於指定集合。

**NotIn**　Label 的值不屬於指定集合，或該 Label Key 不存在。

**Exists**　指定的 Label Key 存在。

**DoesNotExist**　指定的 Label Key 不存在。

## 情境 B：Deployment 與 Pod 的 Label 關係（20 分）

假設有以下 Deployment：

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: rag-backend
  namespace: rag
  labels:
    team: ai
    environment: prod
spec:
  replicas: 3
  selector:
    matchLabels:
      app: fastapi
      environment: prod
  template:
    metadata:
      labels:
        app: fastapi
        environment: prod
        version: v1
    spec:
      containers:
        - name: backend
          image: rag-fastapi:v1
          ports:
            - containerPort: 8000
```

### B-1. 這份 YAML 是否符合 Deployment 的 Selector 驗證條件？

**答案**　是。

Selector 要求：

```yaml
app: fastapi
environment: prod
```

Pod Template 同時具有以上兩個 Label，因此符合條件。

### B-2. 未來建立的 Pod 是否會具有 `team: ai` 的 Label？

**答案**　不會。

`team: ai` 位於 Deployment 外層的 `metadata.labels`，是 Deployment 自己的 Label，不是 Pod 的 Label。

Pod 的 Label 由 `spec.template.metadata.labels` 決定。

### B-3. `spec.selector.matchLabels` 沒有 `version: v1`，但 Pod Template 有，是否會造成錯誤？為什麼？

**答案**　不會。

因為 Selector 要求的條件，Pod Template 都已經滿足。

Pod Template 可以具有 Selector 沒有要求的額外 Label。

兩者不需要完全相同，只需要符合匹配條件。

### B-4. 如果只修改 Deployment 外層的 `metadata.labels.team`，是否會觸發 Rolling Update？

**答案**　不會。

只有合法修改 Deployment 的 `spec.template`，才會觸發 Deployment Rollout。

原因： Deployment 外層的 metadata 是 Deployment 自己的資訊，並沒有改變未來建立的 Pod 規格，因此不需要替換 Pod。

### B-5. Deployment 已成功建立後，如果希望將 `spec.selector.matchLabels.app` 從 fastapi 改為 backend，並同時修改 Pod Template 的 Label，能否直接使用 `kubectl apply` 更新原本的 Deployment？

**答案**　不可以。

apps/v1 Deployment 的 `spec.selector` 是 Immutable（不可變更）。

即使修改後的 Selector 和 Pod Template 仍然匹配，API Server 也會拒絕更新。

可能出現以下錯誤：

```text
spec.selector: Invalid value: ...: field is immutable
```

解決方式：

測試環境： 刪除舊 Deployment，再建立新的 Deployment。

正式環境：

1. 建立具有不同 Selector 的新 Deployment。
2. 等待新 Pod Ready。
3. 切換 Service Selector 至新的 Pod。
4. 確認服務正常。
5. 移除舊 Deployment。

### 補充：哪些欄位可以修改？是否觸發 Rollout？

| 欄位 | 可修改 | Rollout |
|-------------------------------|--------|---------|
| `metadata.name` | 否 | 否 |
| `metadata.namespace` | 否 | 否 |
| `metadata.labels` | 是 | 否 |
| `metadata.annotations` | 是 | 否 |
| `spec.replicas` | 是 | 否 |
| `spec.selector` | 否 | 否 |
| `spec.template.metadata.labels` | 是* | 是 |
| `spec.template` 的 annotations | 是 | 是 |
| Container Image | 是 | 是 |
| Container env | 是 | 是 |
| Container resources | 是 | 是 |

\* 修改後仍須符合原本 Selector 的匹配條件。

> 注意： Rollout 是部署版本更新。RollingUpdate 是執行版本更新的其中一種策略。

## 情境 C：Service 與 Selector 故障分析（25 分）

假設目前有四個 Pod，全部位於 rag Namespace 且 Ready。

| Pod | app | environment | IP |
|---------------|-----------|-------------|-------------|
| fastapi-abc | fastapi | prod | 10.244.1.10 |
| fastapi-def | fastapi | prod | 10.244.2.11 |
| fastapi-dev | fastapi | dev | 10.244.1.12 |
| embedding-xyz | embedding | prod | 10.244.2.13 |

Service YAML：

```yaml
apiVersion: v1
kind: Service
metadata:
  name: fastapi-service
  namespace: rag
spec:
  type: ClusterIP
  selector:
    app: fastapi
    environment: prod
  ports:
    - port: 80
      targetPort: 8000
```

### C-1. 正常情境

**這個 Service 會選中哪些 Pod？**

**答案**　fastapi-abc、fastapi-def。

### C-2. Selector 設定錯誤

假設 Service Selector 改為：

```yaml
selector:
  app: backend
  environment: prod
```

**會選中幾個 Pod？即使所有 Pod 都正常 Running，Frontend 還能呼叫 FastAPI 嗎？**

**答案**　會選中 0 個 Pod。

當 Service Selector 選不到任何 Pod 時，即使 FastAPI 的所有 Pod 都正常 Running，Frontend 仍然無法透過該 Service 成功呼叫 FastAPI。

原因： Service 沒有可用的後端 Endpoint。

### C-3. Selector 條件不足

假設 Service Selector 改為：

```yaml
selector:
  app: fastapi
```

**會選中哪些 Pod？可能造成什麼問題？**

**答案**　fastapi-abc、fastapi-def、fastapi-dev。

因為沒有指定 `environment: prod`，所以 DEV 的 Pod 也被選中。

可能導致正式環境的使用者流量被送往測試環境。

### C-4. Pod IP 改變

假設 fastapi-abc 被刪除，ReplicaSet Controller 建立了一個新 Pod。

```yaml
name: fastapi-ghi
ip: 10.244.3.20
labels:
  app: fastapi
  environment: prod
```

新 Pod 已 Ready，Service 使用原本正確的 Selector。

**Service 是否需要手動修改 YAML，才能將流量傳送至新 Pod？為什麼？**

**答案**　不需要。

因為 Service 是透過 Pod Label 選擇 Pod，而不是透過固定 Pod IP 選擇。

EndpointSlice Controller 會根據 Service Selector 與 Pod 狀態更新後端 Endpoint 資訊。

kube-proxy 或替代網路實作，則根據最新的 Endpoint 資訊更新流量轉發機制。

運作流程：

1. Pod 被刪除
2. ReplicaSet Controller 建立新 Pod
3. Scheduler 選擇 Node
4. Kubelet 啟動 Container
5. 新 Pod 取得 IP 並進入 Ready
6. EndpointSlice Controller 更新後端資訊
7. kube-proxy 或替代網路實作更新轉發規則
8. Service 流量可以傳送至新 Pod

Frontend 不需要修改 FastAPI 的存取網址。

### C-5. 物件關係

**Service 是透過以下哪一種資訊選擇 Pod？**

- Deployment Name
- Deployment Label
- ReplicaSet Name
- Pod Name
- Pod Label

**答案**　Pod Label。

**Service 是否負責管理或建立它選中的 Pod？**

**答案**　不會。

Service 負責提供固定存取入口及服務流量轉發。

Deployment 管理的 Pod 則由 ReplicaSet Controller 負責維持期望副本數。

## 情境 D：獨立撰寫 YAML（25 分）

需求： 部署 Embedding Model，並區分 DEV 和 PROD 環境。

兩個 Deployment 都位於 rag Namespace。

| 設定 | DEV | PROD |
| --- | --- | --- |
| Deployment 名稱 | `embedding-dev` | `embedding-prod` |
| Replicas | `1` | `3` |
| Deployment Label | `team: ai` | `team: ai` |
| Pod Label | `app: embedding` | `app: embedding` |
| Pod Label | `environment: dev` | `environment: prod` |
| Pod Label | `version: v2` | `version: v1` |
| Container 名稱 | `embedding` | `embedding` |
| Image | `embedding-model:v2` | `embedding-model:v1` |
| Port | `8080` | `8080` |

額外要求：

1. 兩個 Deployment 的 Selector 不可互相重疊。
2. 未來 Image 升級時不需要修改 Selector。
3. 可透過 `team: ai` 一起查詢兩個 Deployment。
4. 可透過 environment 分別查詢 DEV 和 PROD 的 Pod。

### 完整正確 YAML

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: embedding-dev
  namespace: rag
  labels:
    team: ai
spec:
  replicas: 1
  selector:
    matchLabels:
      app: embedding
      environment: dev
  template:
    metadata:
      labels:
        app: embedding
        environment: dev
        version: v2
    spec:
      containers:
        - name: embedding
          image: embedding-model:v2
          ports:
            - containerPort: 8080
---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: embedding-prod
  namespace: rag
  labels:
    team: ai
spec:
  replicas: 3
  selector:
    matchLabels:
      app: embedding
      environment: prod
  template:
    metadata:
      labels:
        app: embedding
        environment: prod
        version: v1
    spec:
      containers:
        - name: embedding
          image: embedding-model:v1
          ports:
            - containerPort: 8080
```

### D-1. 為什麼 Selector 不能只使用 environment？

例如：

```yaml
selector:
  matchLabels:
    environment: dev
```

問題： 如果 FastAPI、vLLM、Frontend 也具有 `environment: dev`，就會符合 Embedding Deployment 的 Selector 條件。

雖然 OwnerReference 可以避免直接接管其他控制器 已經擁有的 Pod，但仍應避免 Controller Selector 重疊。

較好的設計：

```yaml
selector:
  matchLabels:
    app: embedding
    environment: dev
```

同時限定應用程式種類及部署環境。

### D-2. 為什麼 Selector 不應包含 version？

例如不建議這樣寫：

```yaml
selector:
  matchLabels:
    app: embedding
    environment: prod
    version: v1
```

原因： Deployment 建立後，Selector 不可修改。

未來升級 V2 時，如果將 Pod 的 version 改成 v2，就會不符合原本 Selector 的 `version: v1` 條件。

因此： Selector 應該使用長期穩定的 Label。容易改變的版本資訊應放在 Pod Template Label，而不是 Deployment Selector。

### D-3. 如何將 PROD 從 V1 升級到 V2？

以下欄位維持不變：

```yaml
selector:
  matchLabels:
    app: embedding
    environment: prod
```

修改 Pod Template：

```yaml
template:
  metadata:
    labels:
      app: embedding
      environment: prod
      version: v2
  spec:
    containers:
      - name: embedding
        image: embedding-model:v2
        ports:
          - containerPort: 8080
```

執行：

```bash
kubectl apply -f embedding.yaml
```

Deployment Controller 就會進行版本更新。

### D-4. YAML List 與 Object 的差異

錯誤：

```yaml
ports:
  containerPort: 8080
```

正確：

```yaml
ports:
  - containerPort: 8080
```

因為 ports 是 List，可以包含多個 Port。

例如：

```yaml
ports:
  - containerPort: 8080
  - containerPort: 9090
```

### 常見資料結構

| 欄位 | 資料結構 |
| --- | --- |
| `metadata` | Object |
| `labels` | Map |
| `matchLabels` | Map |
| `containers` | List |
| `ports` | List |
| `env` | List |
| `volumes` | List |
| `volumeMounts` | List |

可以透過 kubectl explain 查詢欄位定義：

```bash
kubectl explain deployment.spec.template.spec.containers.ports
```

## 情境 E：kubectl Label 操作（10 分）

假設所有資源位於 rag Namespace。

### E-1. 查看所有 Pod，並顯示每個 Pod 的 Labels。

```bash
kubectl get pods -n rag --show-labels
```

### E-2. 查看所有具有 `app: fastapi` Label 的 Pod。

```bash
kubectl get pods -n rag -l app=fastapi
```

### E-3. 查看同時具有 `app: fastapi` 及 `environment: prod` 的 Pod。

```bash
kubectl get pods -n rag -l app=fastapi,environment=prod
```

### E-4. 查看所有具有 `team: ai` Label 的 Deployment。

```bash
kubectl get deployment -n rag -l team=ai
```

### E-5. 為名稱為 test-pod 的獨立 Pod 新增 `environment: dev`。

```bash
kubectl label pod test-pod -n rag environment=dev
```

### 補充指令

```bash
# 查看所有 DEV Pod
kubectl get pods -n rag -l environment=dev

# 查看所有 PROD Pod
kubectl get pods -n rag -l environment=prod

# 查看所有 Embedding PROD Pod 並顯示 Labels
kubectl get pods -n rag -l app=embedding,environment=prod --show-labels

# 查看 Pod IP、Node 及 Labels
kubectl get pods -n rag -o wide --show-labels

# 篩選 app 為 fastapi 或 vllm 的 Pod
kubectl get pods -n rag -l 'app in (fastapi,vllm)'

# 篩選具有 environment Label 的 Pod
kubectl get pods -n rag -l environment

# 新增 Label
kubectl label pod test-pod -n rag team=ai

# 修改已存在的 Label
kubectl label pod test-pod -n rag environment=prod --overwrite

# 移除 Label
kubectl label pod test-pod -n rag team-

# 篩選後批次新增 Label
kubectl label pods -n rag -l app=fastapi team=ai
```

### kubectl 指令參數

| 參數 | 用途 |
| --- | --- |
| `-n` | 指定 Namespace |
| `-l` | 篩選符合 Label 條件的物件 |
| `--show-labels` | 顯示物件的 Labels |
| `-A` | 查詢所有 Namespace |
| `-o wide` | 顯示更多資訊 |
| `--overwrite` | 允許覆蓋既有 Label |

> 注意： -l 是篩選 Label，不是新增 Label。

`kubectl label` 才是新增、修改、移除 Label 的指令。

對於 Deployment 管理的 Pod，通常應修改 Deployment 的 Pod Template Label，而不是直接修改 Pod 的 Label。

直接修改 Pod Label 可能影響 Service 或 Controller 的匹配關係，而且手動修改不一定會保留到下一個 Pod。

## 額外問題 1：什麼是 Rolling Update？

**什麼叫做「使用預設 RollingUpdate 策略，且更新至尚未存在的 Pod Template 版本」？**

Rolling Update 就是一邊建立新版 Pod，一邊移除舊版 Pod，而不是一次全部刪除。

例如目前有 3 個 V1 Pod，要升級至 V2。

簡化過程：

| 階段 | V1 Pod 數 | V2 Pod 數 |
| --- | --- | --- |
| 更新前 | 3 | 0 |
| 建立新版 Pod | 3 | 1 |
| 新版可用，移除一個舊版 Pod | 2 | 1 |
| 建立新版 Pod | 2 | 2 |
| 移除舊版 Pod | 1 | 2 |
| 建立新版 Pod | 1 | 3 |
| 更新完成 | 0 | 3 |

這樣可以盡量讓服務在更新期間不中斷。

實際更新過程取決於：

- maxSurge
- maxUnavailable
- Pod 的 Ready / Available 狀態
- Cluster 是否有足夠資源

**什麼叫尚未存在的 Pod Template 版本？**

Deployment Controller 會根據 Pod Template 建立或尋找對應版本的 ReplicaSet。

假設依序部署 V1、V2、V3：

| 部署完成後 | ReplicaSet-1（V1） | ReplicaSet-2（V2） | ReplicaSet-3（V3） |
| --- | --- | --- | --- |
| 首次部署 V1 | 3 | — | — |
| 升級至 V2 | 0 | 3 | — |
| 升級至 V3 | 0 | 0 | 3 |
| 回滾至 V1 | 3 | 0 | 0 |

數字代表 Pod 數量，`—` 表示尚未建立。

以上為每次更新完成後的狀態，假設舊 ReplicaSet 尚未被清理。

第一次升級 V2： 沒有符合 V2 Pod Template 的 ReplicaSet，所以建立新的 ReplicaSet。

第一次升級 V3： 沒有符合 V3 Pod Template 的 ReplicaSet，所以建立新的 ReplicaSet。

回滾至 V1： 如果原本 V1 的 ReplicaSet 還存在，就可以重新使用它，而不需要建立另一個 ReplicaSet。

> 注意： Kubernetes 是根據整個 Pod Template 判斷版本，而不只是 Container Image Tag。

例如修改以下欄位都會觸發 Rollout：

- Container image
- Container env
- Container resources
- Pod Template labels
- Pod Template annotations

但修改以下欄位不會觸發 Rollout：

- Deployment 外層 `metadata.labels`
- Deployment 外層 `metadata.annotations`
- `spec.replicas`

### 簡單記憶

修改 replicas： 調整 ReplicaSet 所管理的 Pod 數量。

修改 Pod Template： 進行版本更新，建立或重新使用對應的 ReplicaSet。

修改 Deployment 外層 metadata： 只修改 Deployment 自己的資訊。

## 額外問題 2：為什麼 Deployment 有 Namespace，但 Pod Template 沒有寫 Namespace？

查看所有 rag Namespace 的 Pod：

```bash
kubectl get pods -n rag --show-labels
```

但 Pod 本身沒有寫 `namespace: rag`，只有 Deployment 有寫，為什麼查得到？

因為 Deployment 建立的 ReplicaSet，以及 ReplicaSet 建立的 Pod，都會位於相同的 Namespace。

例如：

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
        - name: backend
          image: fastapi:v1
```

雖然 Pod Template 沒有寫 `namespace: rag`，但實際建立出來的 Pod 仍然會有 Namespace。

運作關係：

```text
Namespace: rag
└── Deployment: fastapi
    └── ReplicaSet
        ├── Pod 1
        ├── Pod 2
        └── Pod 3
```

Deployment Controller： 在相同 Namespace 建立 ReplicaSet。

ReplicaSet Controller： 在相同 Namespace 建立 Pod。

因此不需要在 Pod Template 另外指定 Namespace。

### 如何驗證？

```bash
kubectl get pods -n rag -o yaml
```

實際 Pod 資訊會類似：

```yaml
apiVersion: v1
kind: Pod
metadata:
  name: fastapi-7bd89-abc12
  namespace: rag
  labels:
    app: fastapi
```

所以 Pod 本身其實具有 Namespace，只是由控制器在建立時指定，不需要自己填寫。

## 額外問題 3：為什麼一直要寫 `-n rag`？如果沒有會怎樣？

Namespace 可以想像成學校裡不同的教室。

Cluster：整間學校。Namespace：不同教室。Pod、Deployment、Service：教室內的物件。

例如：

```text
Kubernetes Cluster
├── default
│   ├── nginx
│   └── test-pod
├── rag
│   ├── fastapi
│   ├── embedding
│   └── vllm
└── monitoring
    ├── prometheus
    └── grafana
```

假設目前 kubectl Context 使用 default Namespace。

| 指令 | 查詢範圍 | 範例結果 |
| --- | --- | --- |
| `kubectl get pods` |  查看目前 Namespace（default）中的所有 Pod。| 、nginx、test-pod |
| `kubectl get pods -n rag` |  查看 rag Namespace 中的所有 Pod。| 、fastapi、embedding、vllm |
| `kubectl get pods -n monitoring` |  查看 monitoring Namespace 中的所有 Pod。| 、prometheus、grafana |
| `kubectl get pods -A` |  查看所有 Namespace 中的所有 Pod。| 全部 Pod |

**如果沒有指定 `-n rag`，會發生什麼事？**

kubectl 會使用目前 Context 設定的 Namespace。

如果 Context 沒有設定 Namespace，就會使用 default Namespace。

可能發生以下問題：

1. 查不到原本想查詢的 Pod。
2. 顯示其他 Namespace 的資源。
3. 修改到錯誤的資源。
4. 刪除到其他 Namespace 中同名的資源。

> 注意： 不寫 `-n rag` 並不代表查詢所有 Namespace。

**可以不要每次都寫 `-n rag` 嗎？**

**答案**　可以。

將目前 kubectl Context 的預設 Namespace 設定為 rag：

```bash
kubectl config set-context --current --namespace=rag
```

之後：

```bash
kubectl get pods
```

等同於：

```bash
kubectl get pods -n rag
```

查看目前 Context：

```bash
kubectl config current-context
```

查看目前 Context 設定：

```bash
kubectl config view --minify
```

查看所有 Namespace：

```bash
kubectl get namespaces
```

切回 default Namespace：

```bash
kubectl config set-context --current --namespace=default
```

> 建議： 正式環境執行修改或刪除操作前，應確認目前 Context、Cluster 和 Namespace，並盡量明確指定 Namespace。

## 額外問題 4：為什麼 `kubectl apply` 不需要 `-n rag`？

```bash
kubectl apply -f deployment.yaml
```

為什麼不用加 `-n rag`？

因為 YAML 本身已經指定 Namespace。

例如：

```yaml
metadata:
  name: fastapi
  namespace: rag
```

kubectl 讀取 YAML 時，就知道要在哪個 Namespace 建立資源。

但是：

```bash
kubectl get pods
```

這個指令沒有讀取 deployment.yaml，所以不知道你想查詢 rag Namespace。

因此必須透過 `-n rag` 指定，或者事先設定目前 Context 的 Namespace。

整理：

| 指令 | Namespace 的來源 |
| --- | --- |
| `kubectl apply -f deployment.yaml` | 使用 YAML 指定的 Namespace。|
| `kubectl delete -f deployment.yaml` | 使用 YAML 指定的 Namespace。|
| `kubectl get pods` | 使用目前 Context 的 Namespace。|
| `kubectl get pods -n rag` | 明確指定 rag Namespace。|
| `kubectl get pods -A` | 查詢所有 Namespace。|

如果 YAML 沒有指定 Namespace，apply 也會使用目前 Context 的 Namespace，或透過 -n 指定的 Namespace。

## 額外問題 5：Label、Selector、OwnerReference 的差異

**Label**　物件所具有的標籤。

**Selector**　定義要選擇哪些符合 Label 條件的物件。

**OwnerReference**　記錄資源物件的擁有關係。

**Service Selector**　用來選擇後端 Pod，建立流量轉發關係。

**Deployment Selector**　定義 Deployment 所使用的匹配條件，搭配 Controller 及 OwnerReference 管理 ReplicaSet。

**ReplicaSet Selector**　搭配 OwnerReference 管理 Pod，維持指定的期望副本數。

整體關係：

```text
Deployment ── 管理版本 ──▶ ReplicaSet ── 維持副本數 ──▶ Pod
Frontend ──▶ Service ── 透過 Selector 選擇後端 ──▶ Pod
```

最重要的觀念：

> Selector 匹配關係 不等於 Controller 擁有關係 不等於 Service 流量轉發關係。

## 本題核心觀念總整理

1. Label 是標籤，Selector 是選擇條件。
2. Selector 的不同條件之間是 AND。
3. In 運算子的多個 values 具有 OR 的效果。
4. Deployment 自身 Label 與 Pod Label 是不同的。
5. Pod Template 必須滿足 Selector 的所有條件，但可以具有額外的 Label。
6. Deployment 建立後，`spec.selector` 不可直接修改。
7. Deployment Selector 應使用長期穩定的識別資訊。
8. Selector 應避免與其他 Controller 的 Selector 重疊。
9. 不建議將 version 放入 Deployment Selector。
10. 修改 Deployment 外層 metadata 不會觸發 Rollout。
11. 修改 Deployment `spec.template` 會觸發 Rollout。
12. 修改 `spec.replicas` 只調整期望副本數，不會因此建立新的部署版本。
13. 新的 Pod Template 可以建立新的 ReplicaSet； 已保留的舊版本 ReplicaSet 可以重新使用。
14. Service 透過 Pod Label 選擇 Pod，而不是依靠 Pod Name 或固定 Pod IP。
15. Service 不負責建立或維持 Pod 數量。
16. EndpointSlice Controller 負責更新服務的後端資訊。
17. Deployment、ReplicaSet、Pod 位於相同 Namespace。
18. -n 是指定 Namespace。
19. -l 是篩選 Label。
20. `kubectl label` 是新增、修改或移除 Label。
21. `--show-labels` 是顯示 Label。
22. 不寫 -n 時，使用目前 Context 的 Namespace； 如果沒有設定，則使用 default。
23. -A 是查詢所有 Namespace。
24. containers、ports、env 都是 List，撰寫 YAML 時需要注意 "-"。
25. `kubectl apply` 不代表所有欄位都可以更新，仍然必須符合 Kubernetes API 的驗證及欄位限制。

## 課程進度

第二階段：YAML 撰寫與 kubectl 實際操作

| 題號 | 主題 | 進度 |
| --- | --- | --- |
| 1 | YAML 基本結構 | 已完成 |
| 2 | Pod YAML 撰寫 | 已完成 |
| 3 | Deployment YAML 撰寫 | 已完成 |
| 4 | Labels 與 Selector | 已完成 |
| 5 | Service YAML 撰寫 | **下一題** |
| 6 | ConfigMap 與 Secret | — |
| 7 | Volume、VolumeMount、PVC | — |
| 8 | StatefulSet YAML 撰寫 | — |
| 9 | Job、CronJob、DaemonSet | — |
| 10 | Namespace 與 Context | — |
| 11 | kubectl 資源管理 | — |
| 12 | kubectl 狀態檢查與除錯 | — |
| 13 | Scaling、Rolling Update、Rollback | — |
| 14 | Readiness、Liveness、Startup Probe | — |
| 15 | FastAPI 多元件部署實戰 | — |

> 目前進度：4 / 15 第 4 題最終得分：99 / 100

> 備註：目前為手寫 YAML 及觀念驗收，尚未在實際 Kubernetes Cluster 執行部署驗證。
