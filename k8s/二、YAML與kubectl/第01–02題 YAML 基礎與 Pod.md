# Kubernetes YAML 與 kubectl

**練習重點**　從 Deployment 與 Pod 的 YAML 結構，練習判讀狀態、處理故障與操作 `kubectl`。

## 第 1 題｜YAML 結構理解

### 情境 A｜YAML 結構理解（25 分）

#### 範例一｜FastAPI Deployment

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: fastapi
  namespace: rag
  labels:
    app: fastapi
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
```

**1. `apiVersion: apps/v1` 代表什麼？這是 Kubernetes Cluster 的版本嗎？**

apps 是 API 群組，v1 是該群組的 API 版本。Cluster 的版本有自己的版本號。

**2. `kind: Deployment` 的作用是什麼？**

指定這份 YAML 要建立的資源類型是 Deployment。

**3. `metadata` 和 `spec` 各有什麼用途？**

`metadata` 記錄資源名稱、Namespace、標籤等識別資訊。`spec` 描述資源應該具備的狀態。

**4. `metadata.name` 和 `containers` 裡的 name 有什麼差異？**

外層的 `metadata.name` 是 Deployment 的名稱。`containers` 裡的 name 是 Pod 內某個 Container 的名稱。範例中兩者剛好都叫 fastapi。

**5. 為什麼 YAML 有兩個 `metadata` 和兩個 `spec`？**

| 欄位 | 描述的對象 |
| --- | --- |
| `metadata` | Deployment 的識別資訊 |
| `spec` | Deployment 的期望狀態，例如副本數與 Selector |
| `spec.template.metadata` | 未來建立的 Pod 的識別資訊，例如標籤 |
| `spec.template.spec` | 未來建立的 Pod 的規格，例如 Container、Image、Port |

**6. 這份 YAML 沒有 `status`，仍可以部署嗎？**

可以。YAML 裡的 `spec` 宣告期望狀態，Kubernetes 會自行更新 `status`，反映目前觀察到的狀態。

### 情境 B｜Labels 與 Selector 初步理解（20 分）

| 位置 | 範例值 | 用途 |
| --- | --- | --- |
| A：`metadata.labels` | `app: fastapi` | 貼在 Deployment 本身的標籤 |
| B：`spec.selector.matchLabels` | `app: fastapi` | 定義這個 Deployment 要選擇哪些 Pod |
| C：`spec.template.metadata.labels` | `app: fastapi` | 定義新建的 Pod 會帶有哪些標籤 |

**1. 哪兩個位置必須符合匹配條件？**

B 和 C。Pod 範本的標籤必須符合 Selector。

**2. 如果 A 改成 `app: rag-backend`，B、C 維持原值，可以正常建立 Deployment 嗎？**

可以。A 只改到 Deployment 本身的標籤。

**3. 如果 B 改成 `app: rag-backend`，A、C 維持原值，可以正常建立 Deployment 嗎？**

不行。B 要選擇 `app: rag-backend`，但 C 建立的 Pod 帶的是 `app: fastapi`。

### 情境 C｜Desired State 與 Actual State（20 分）

**1. `spec.replicas` 和 `status.replicas` 有什麼差異？**

`spec.replicas` 是期望副本數。`status.replicas` 是系統目前觀察到的非終止中副本數。

**2. 目前建立了幾個非終止中的 Pod 副本？**

依照片中的答案，有 3 個。

**3. 目前有幾個 Pod 處於 Ready 狀態？**

依照片中的答案，有 2 個。

**4. 如果希望增加到 5 個 Pod，應該改 `spec` 還是 `status`？為什麼？**

把 Deployment 的 `spec.replicas` 改成 5。Deployment Controller 會調整 ReplicaSet 的期望副本數，再由 ReplicaSet Controller 建立缺少的 Pod。

### 情境 D｜獨立撰寫 YAML（25 分）

#### 範例二｜Embedding Model Deployment

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: embedding-model
  namespace: rag
  labels:
    app: embedding-model
spec:
  replicas: 2
  selector:
    matchLabels:
      app: embedding-model
  template:
    metadata:
      labels:
        app: embedding-model
    spec:
      containers:
        - name: embedding
          image: embedding-model:v1
          ports:
            - containerPort: 8080
          env:
            - name: MODEL_NAME
              value: bge-m3
```

### 情境 E｜`kubectl` 基礎操作（10 分）

| 操作 | 指令 |
| --- | --- |
| 將 `embedding.yaml` 部署至 Kubernetes | `kubectl apply -f embedding.yaml` |
| 查看 rag Namespace 中的所有 Deployment | `kubectl get deployment -n rag` |
| 查看 rag Namespace 中的所有 Pod | `kubectl get pods -n rag` |
| 查看 embedding-model Deployment 的詳細資訊 | `kubectl describe deployment embedding-model -n rag` |
| 刪除 `embedding.yaml` 所定義的資源 | `kubectl delete -f embedding.yaml` |

## 第 2 題｜Pod YAML 撰寫與生命週期

### 情境 A｜Pod YAML 結構理解（20 分）

**1. 為什麼 Pod 的 `apiVersion` 是 v1，Deployment 則是 apps/v1？**

Pod 屬於 Core API 群組，所以寫 v1。Deployment 屬於 apps API 群組，所以寫 apps/v1。

**2. 為什麼 Pod YAML 只有一個 `metadata` 和一個 `spec`？**

這份 YAML 直接描述一個 Pod，本身就有 `metadata` 和 `spec`。Deployment 則另外用 `spec.template` 描述它將建立的 Pod。

**3. 為什麼 `containers` 是 List？**

一個 Pod 可以包含多個 Container，所以用清單逐一描述。

**4. `restartPolicy: Always` 的用途是什麼？**

只要 Pod 還在原 Node 上執行，Container 無論正常結束或異常退出，Kubelet 都會在同一個 Pod 內重啟它。

**5. 設定 `containerPort: 8000` 後，公司使用者就能透過 Node IP:8000 存取 FastAPI 嗎？**

`containerPort` 只宣告 Container 使用的 Port。單靠這個欄位無法開放 Node 的 8000 Port，也無法把服務暴露給外部使用者。

### 情境 B｜多 Container Pod（20 分）

#### 範例三｜FastAPI 與 Log Agent

```yaml
apiVersion: v1
kind: Pod
metadata:
  name: rag-backend
  namespace: rag
spec:
  containers:
    - name: fastapi
      image: rag-fastapi:v1
      ports:
        - containerPort: 8000
    - name: log-agent
      image: log-agent:v1
      ports:
        - containerPort: 9000
```

**1. 這份 YAML 會建立幾個 Pod、幾個 Container？**

1 個 Pod、2 個 Container。

**2. Scheduler 能將兩個 Container 分配到不同 Node 嗎？**

同一個 Pod 裡的 Container 會一起被分配到同一台 Node。Pod 是 Scheduler 的調度單位。

**3. 兩個 Container 各自有不同的 Pod IP 嗎？**

兩個 Container 共用同一個 Pod IP 與網路空間。

**4. log-agent 可以透過 `localhost:8000` 呼叫 fastapi 嗎？**

可以，前提是 FastAPI 正在該 Pod 內監聽 Port 8000。

**5. 如果兩個 Container 都嘗試監聽 0.0.0.0:8000，會發生什麼事？**

兩者共用同一個網路空間，後嘗試綁定同一個 Port 的程式會遇到 Port 已被占用的錯誤。

### 情境 C｜Pod 生命週期與故障恢復（25 分）

- 架構 A直接建立 Pod。
- 架構 B透過 Deployment 建立 Pod。
- 兩者皆使用 `restartPolicy: Always`。

| 事件 | 架構 A：直接建立 Pod | 架構 B：透過 Deployment 建立 |
| --- | --- | --- |
| FastAPI Container crash，Node 正常 | Kubelet 在原 Pod 內重啟 Container | Kubelet 在原 Pod 內重啟 Container |
| Pod 被手動刪除 | 需要手動建立新 Pod | Deployment 所管理的 ReplicaSet 會補建 Pod |
| Worker Node 永久故障 | 需要手動在可用的 Node 上重建 Pod | 原 Pod 被判定需替換後，ReplicaSet 會補建 Pod，由 Scheduler 調度到可用的 Node |

**Container 被重啟時，一定會建立新 Pod 嗎？**

Container 可以在同一個 Pod 內重啟。

**`restartPolicy: Always` 代表 Pod 被刪除後也會自動重建嗎？**

`restartPolicy` 管的是 Pod 內的 Container 重啟。Pod 被刪除後是否會補建，取決於它是否有 ReplicaSet 等控制器維持副本數。

> 原筆記更正：照片把 Container crash 寫成重建 Pod、把 Deployment 遇到 Node 故障寫成重建 Node，並將 `restartPolicy: Always` 誤認為會補建被刪除的 Pod。上表依三種事件更正了恢復方式。

### 情境 D｜獨立撰寫 Pod YAML（25 分）

#### 範例四｜RAG Worker 與 Monitor

```yaml
apiVersion: v1
kind: Pod
metadata:
  name: rag-worker
  namespace: rag
  labels:
    app: rag-worker
spec:
  restartPolicy: Always
  containers:
    - name: embedding
      image: embedding-model:v1
      ports:
        - containerPort: 8080
      env:
        - name: MODEL_NAME
          value: bge-m3
        - name: LOG_LEVEL
          value: INFO
    - name: monitor
      image: monitor-agent:v1
      ports:
        - containerPort: 9090
      env:
        - name: INTERVAL
          value: "10"
```

### 情境 E｜`kubectl` 實際操作（10 分）

將上方的 Pod 設定存成 `rag-worker.yaml`，再依序練習以下指令。

| 操作 | 指令 |
| --- | --- |
| 1. 建立 rag-worker Pod | `kubectl apply -f rag-worker.yaml` |
| 2. 查看 rag Namespace 中 Pod 的 IP 與所在 Node | `kubectl get pods -n rag -o wide` |
| 3. 查看 rag-worker Pod 的詳細資訊 | `kubectl describe pod rag-worker -n rag` |
| 4. 查看 rag-worker 中 embedding Container 的 Logs | `kubectl logs rag-worker -n rag -c embedding` |
| 5. 進入 rag-worker 中 monitor Container 的 Shell（假設 Image 內有 /bin/sh） | `kubectl exec -it rag-worker -n rag -c monitor -- /bin/sh` |
