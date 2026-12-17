# 第 3 題｜Deployment YAML 撰寫

> **練習重點**　理解 Deployment 與 Pod 的結構關係、撰寫多 Container Deployment、判讀部署狀態，以及透過 `kubectl` 進行故障排查。

## 情境 A｜獨立撰寫 Deployment YAML（50 分）

你要將前一題手動建立的 `rag-worker` Pod 改成由 Deployment 管理。每個 Pod 仍然執行 `embedding` 和 `monitor` 兩個 Container，並維持 2 個 Pod 副本。

請撰寫完整的 `rag-worker-deployment.yaml`，符合以下條件。

### Deployment 設定

| 項目 | 設定 |
| --- | --- |
| 資源類型 | `Deployment` |
| Deployment 名稱 | `rag-worker` |
| Namespace | `rag` |
| 副本數 | `2` |
| Pod 標籤 | `app: rag-worker` |

### Container 設定

| 項目 | Container 1 | Container 2 |
| --- | --- | --- |
| 名稱 | `embedding` | `monitor` |
| Image | `embedding-model:v1` | `monitor-agent:v1` |
| Container Port | `8080` | `9090` |
| 環境變數 | `MODEL_NAME=bge-m3`、`LOG_LEVEL=INFO` | `INTERVAL="10"` |

### 參考答案｜`rag-worker-deployment.yaml`

```yaml
apiVersion: apps/v1
kind: Deployment

metadata:
  name: rag-worker
  namespace: rag
  labels:
    app: rag-worker

spec:
  replicas: 2
  selector:
    matchLabels:
      app: rag-worker

  template:
    metadata:
      labels:
        app: rag-worker
    spec:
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

### Deployment 結構理解

| 欄位 | 用途 |
| --- | --- |
| `metadata` | Deployment 本身的識別資訊 |
| `spec.replicas` | 我要維持幾個 Pod？ |
| `spec.selector.matchLabels` | 我要管理哪些 Pod？ |
| `spec.template` | 我要建立什麼樣的 Pod？ |
| `spec.template.metadata` | Pod 的識別資訊 |
| `spec.template.spec` | Pod 的規格 |
| `spec.template.spec.containers` | Pod 裡面要執行哪些 Container？ |

## 情境 B｜判讀部署結果（25 分）

部署完成後，執行以下指令。

```bash
kubectl get deployment -n rag
```

得到以下結果。

```text
NAME         READY   UP-TO-DATE   AVAILABLE
rag-worker   1/2     2            1
```

### 1. `READY` 的 `1/2` 是在計算 Pod 還是 Container？為什麼？

計算 Pod 數量。因為 Deployment 的 `replicas: 2` 代表期望維持 2 個 Pod，目前只有 1 個 Pod 處於 Ready 狀態。

| 查詢指令 | READY | 代表意義 |
| --- | --- | --- |
| `kubectl get deployment` | `1/2` | 期望 2 個 Pod，目前 1 個 Ready |
| `kubectl get pods` | `1/2` | 該 Pod 有 2 個一般 Container，目前 1 個 Ready |

### 2. 請寫出一條 `kubectl` 指令，只列出 `rag` Namespace 中帶有 `app=rag-worker` 標籤的 Pod，確認哪個 Pod 尚未 Ready。

```bash
kubectl get pods -l app=rag-worker -n rag
```

| 參數 | 用途 |
| --- | --- |
| `get pods` | 列出 Pod |
| `-l` | 根據 Label 篩選資源 |
| `app=rag-worker` | 指定 Label 匹配條件 |
| `-n rag` | 指定 Namespace |

## 情境 C｜故障排查與修正（25 分）

你查到其中一個 Pod 的 `monitor` Container 顯示 `ErrImagePull`。

```text
NAME                       READY   STATUS
rag-worker-7d8f6c-abc12    2/2     Running
rag-worker-7d8f6c-xyz89    1/2     ErrImagePull
```

### 1. 應該使用哪條指令查看該 Pod 的 `Events`，確認 Image 無法下載的原因？

```bash
kubectl describe pod rag-worker-7d8f6c-xyz89 -n rag
```

查看最下方的 `Events`，確認錯誤原因。

```text
Events:
  Warning  Failed  Failed to pull image "monitr-agent:v1"
  Warning  Failed  Error: ErrImagePull
```

> **排查重點**　由於 Image 尚未成功下載，Container 尚未啟動，因此優先使用 `describe` 查看 `Events`。

### 2. 如果發現 Image 名稱拼錯，應該修改 Deployment YAML 的哪個欄位？

在 `spec.template.spec.containers[].image` 中，將 `monitor` 的 Image 從 `monitr-agent:v1` 改為 `monitor-agent:v1`。

```yaml
- name: monitor
  image: monitor-agent:v1
```

### 3. 修改 YAML 後，如何重新套用設定？

```bash
kubectl apply -f rag-worker-deployment.yaml
```

## kubectl 指令用途整理

| 指令 | 用途 |
| --- | --- |
| `get` | 查看資源及目前狀態 |
| `describe` | 查看資源詳細資訊與 Events |
| `logs` | 查看 Container 的程式輸出 |
| `exec` | 在 Container 內執行指令 |
| `apply` | 建立資源或套用更新後的設定 |
