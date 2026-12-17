# 第二階段｜第 5 題：Service YAML 撰寫

> **第一次得分：** 78 / 100　｜　**第二次得分：** 100 / 100　｜　**學習狀態：** 已通過

<details>
<summary>章節導覽</summary>

- [一、Service 基礎觀念](#s1)
- [二、Service 類型](#s2)
- [三、四種 Port 的差異](#s3)
- [情境 A：IP 與 Port 理解（25 分）](#s4)
- [情境 B：Service 類型選擇（15 分）](#s5)
- [情境 C：獨立撰寫 Service YAML（40 分）](#s6)
- [情境 D：故障排查與 kubectl（20 分）](#s7)
- [額外問題 1：ClusterIP 是讓入口多一個進來呼叫 Pod 嗎？](#s8)
- [額外問題 2：為什麼 NodePort 跟 Worker Node 有關？](#s9)
- [額外問題 3：Node 1 沒有 Pod，為什麼還能連到 Node 2？](#s10)
- [額外問題 4：公司使用者為什麼不能直接存取 Pod IP？](#s11)
- [額外問題 5：如果全公司都能存取 Pod IP，Service 有什麼用？](#s12)
- [額外問題 6：如果全公司都可以連 ClusterIP，還需要 NodePort 嗎？](#s13)
- [額外問題 7：Service 是屬於 NodePort 嗎？](#s14)
- [額外問題 8：為什麼可以使用 Service Name 呼叫？](#s15)
- [額外問題 9：rag.company.com 是從哪裡設定的？](#s16)
- [額外問題 10：ClusterIP 與 Headless Service 怎麼選？](#s17)
- [額外問題 11：EndpointSlice 是什麼？](#s18)
- [額外問題 12：kubectl port-forward 是什麼？](#s19)
- [額外問題 13：未來公司的 RAG 系統應該如何設計？](#s20)
- [本題核心觀念總整理](#s21)
- [最重要的元件分工](#s22)
- [課程進度](#s23)

</details>

<a id="s1"></a>

## 一、Service 基礎觀念

Service 是 Kubernetes 的一種資源元件。

**Service 的主要功能：**

1. 提供固定的服務存取入口。
2. 透過 Selector 找到符合條件的 Pod。
3. 將連線分配給可用的後端 Pod。
4. Pod IP 改變時，不需要修改呼叫端的網址。
5. Pod 數量增加或減少時，自動更新後端資訊。
6. 提供穩定的 Service DNS 名稱。

Service 不負責：

- 建立 Pod。
- 維持 Pod 數量。
- 決定 Pod 要部署在哪個 Node。
- 管理 Container Image 版本。
- 完整控制使用者的存取權限。

**Service 與其他元件的關係：**

```text
Deployment
    ↓
管理部署與版本
ReplicaSet
    ↓
維持 Pod 數量
Pod
    ↑
選擇流量後端
Service
    ↑
使用者或其他 Pod
```

<a id="s2"></a>

## 二、Service 類型

Service 是 Kubernetes Resource。 ClusterIP、NodePort、LoadBalancer 是 Service Type。

```text
Service
├── ClusterIP
├── NodePort
├── LoadBalancer
└── ExternalName
```

Headless Service 並不是獨立的 Service Type， 而是透過 clusterIP: None 設定。

### 1. ClusterIP

提供 Kubernetes Cluster 內部的統一服務入口。

**例如：**

```text
Frontend
Pod
    ↓
fastapi-service:80
    ↓
FastAPI Pod:8000
```

適合：

- Frontend 呼叫 FastAPI。
- FastAPI 呼叫 Embedding Model。
- FastAPI 呼叫 vLLM。
- FastAPI 呼叫 PostgreSQL。

**YAML：**

```yaml
spec:
  type: ClusterIP
  selector:
    app: fastapi
  ports:
    - port: 80
      targetPort: 8000
```

### 2. NodePort

在 ClusterIP 的功能上， 額外提供 Node IP + Port 的存取入口。

**例如：**

```text
公司使用者
    ↓
192.168.1.101:30080
    ↓
Kubernetes Service 轉發機制
    ↓
FastAPI Pod:8000
```

**YAML：**

```yaml
spec:
  type: NodePort
  selector:
    app: fastapi
  ports:
    - port: 80
      targetPort: 8000
      nodePort: 30080
```

**NodePort 預設 Port 範圍：**

30000 ～ 32767

此範圍可以由 Cluster 管理者調整。

### 3. LoadBalancer

透過外部負載平衡器提供服務入口。

**例如：**

```text
公司使用者
    ↓
Load Balancer
    ↓
Kubernetes
Service
    ↓
FastAPI Pods
```

**YAML：**

```yaml
spec:
  type: LoadBalancer
  selector:
    app: fastapi
  ports:
    - port: 80
      targetPort: 8000
```

**注意：**

LoadBalancer 需要底層負載平衡基礎設施支援。

自行使用實體 Server 搭建 Kubernetes， 不一定會自動取得 EXTERNAL-IP。

可以透過 MetalLB 等實作提供負載平衡入口。

### 4. Headless Service

不分配虛擬 ClusterIP。

透過 DNS 取得後端 Pod IP。

**例如：**

```text
Vector DB
Pod
    ↓
查詢 Headless Service DNS
    ↓
取得其他 Vector DB Pod IP
```

適合：

- StatefulSet 成員探索。
- 分散式資料庫。
- 需要辨識個別 Pod 的應用程式。

**YAML：**

```yaml
spec:
  type: ClusterIP
  clusterIP: None
  selector:
    app: vector-db
  ports:
    - port: 6333
      targetPort: 6333
```

**注意：**

Headless Service 仍然具有 Service DNS 名稱， 但不提供一般 ClusterIP 的虛擬 IP 負載平衡功能。

### 5. Service 類型比較

| 功能 | ClusterIP | NodePort | LoadBalancer | Headless |
|----------------------|-----------|----------|--------------|----------|
| Service DNS | 有 | 有 | 有 | 有 |
| 虛擬 ClusterIP | 有 | 有 | 通常有 | 無 |
| Service 流量分配 | 有 | 有 | 有 | 無 |
| Node IP + Port 入口 | 無 | 有 | 通常有 | 無 |
| 外部負載平衡入口 | 無 | 無 | 有* | 無 |
| DNS 直接回傳 Pod IP | 否 | 否 | 否 | 是 |

* LoadBalancer 需要底層基礎設施支援。

```text
NodePort = ClusterIP 功能 + Node 層級的存取入口。
```

LoadBalancer 通常建立在 ClusterIP 和 NodePort 的機制上， 但部分 LoadBalancer 實作可以不配置 NodePort。

<a id="s3"></a>

## 三、四種 Port 的差異

| 欄位 | 所屬物件 | 用途 |
|---------------|----------|------------------------------|
| containerPort | Pod | 宣告 Container 使用的 Port |
| targetPort | Service | 流量要轉發到 Pod 的哪個 Port |
| port | Service | Service 本身的存取 Port |
| nodePort | Service | Node 層級的服務存取 Port |

**假設：**

Worker Node  
IP：192.168.1.101 Service  
IP：10.96.0.20 Pod  
IP：10.244.1.5

**Service YAML：**

```yaml
spec:
  type: NodePort
  selector:
    app: fastapi
  ports:
    - port: 80
      targetPort: 8000
      nodePort: 30080
```

**Pod Container：**

```yaml
containers:
  - name: fastapi
    image: rag-fastapi:v1
    ports:
      - containerPort: 8000
```

**存取方式：**

公司外部使用者： http://192.168.1.101:30080

Cluster 內部 Pod 透過 Service IP： http://10.96.0.20:80

Cluster 內部 Pod 透過 Service Name： http://fastapi-service:80

直接呼叫 Pod： http://10.244.1.5:8000

**注意：**

containerPort 只是宣告 Container 使用的 Port， 不會自動讓程式開始監聽該 Port。

**真正重要的是：**

應用程式實際監聽的 Port 必須與 Service targetPort 相符。

**例如 FastAPI 實際監聽 8000：**

```yaml
targetPort: 8000
```

若設定成 targetPort: 9000， 就可能無法成功連線。

<a id="s4"></a>

## 情境 A：IP 與 Port 理解（25 分）

**假設：**

| 資源 | IP | Port |
|------------------|---------------|------|
| Worker Node 1 | 192.168.1.101 | - |
| Worker Node 2 | 192.168.1.102 | - |
| FastAPI Pod 1 | 10.244.1.5 | 8000 |
| FastAPI Pod 2 | 10.244.2.8 | 8000 |
| fastapi-service | 10.96.0.20 | 80 |

**Service YAML：**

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
  ports:
    - port: 80
      targetPort: 8000
```

### A-1. ClusterIP 通訊

假設 Frontend Pod 與 Service 位於相同 Namespace， 所有網路及程式均正常，沒有額外 Port 映射。

| 網址 | 是否可以 |
|----------------------------------|----------|
| http://10.244.1.5:8000 | 可以 |
| http://10.96.0.20:80 | 可以 |
| http://10.96.0.20:8000 | 不可以 |
| http://fastapi-service:80 | 可以 |
| http://192.168.1.101:8000 | 不可以 |

**原因：**

10.244.1.5:8000 直接呼叫 FastAPI Pod。

10.96.0.20:80 透過 Service IP 呼叫 FastAPI。

10.96.0.20:8000 錯誤，Service 的 port 是 80，不是 8000。

fastapi-service:80 透過 Kubernetes DNS 解析 Service IP。

192.168.1.101:8000 錯誤，目前沒有設定 NodePort、hostPort、 hostNetwork 或其他 Port 轉發機制。

### A-2. NodePort 通訊

**現在將 Service 修改為：**

```yaml
spec:
  type: NodePort
  selector:
    app: fastapi
  ports:
    - port: 80
      targetPort: 8000
      nodePort: 30080
```

**Q1：公司使用者應該使用什麼網址存取 FastAPI？**

**答案：**

```text
http://192.168.1.101:30080
```

**或：**

```text
http://192.168.1.102:30080
```

前提是 Node 正常運作，且公司網路允許存取。

**Q2：如果 Node 1 沒有 FastAPI Pod，但 Node 2 有， 使用者仍然可以透過 Node 1 的 30080 存取嗎？**

**答案：** 可以。

**假設使用預設的：**

```yaml
externalTrafficPolicy: Cluster
```

Node 1 可以將流量轉發至 Node 2 的 Pod。

入口 Node 不一定是執行 Pod 的 Node。

**Q3：改成 NodePort 後，Frontend 是否仍然可以透過 fastapi-service:80 呼叫 FastAPI？**

**答案：** 可以。

因為 NodePort 仍然保留 ClusterIP 的功能。

不需要另外建立一個 ClusterIP Service。

<a id="s5"></a>

## 情境 B：Service 類型選擇（15 分）

| 使用情境 | Service 選擇 |
|------------------------------------|------------------|
| FastAPI 呼叫 Embedding Model | ClusterIP |
| 公司使用者直接透過 Node IP 測試 | NodePort |
| 雲端環境需要外部負載平衡入口 | LoadBalancer |
| Vector DB 成員需要彼此的 Pod IP | Headless Service |
| FastAPI 固定入口呼叫 PostgreSQL | ClusterIP |

**B-6：**

**Q：如果自行使用公司的實體 GPU Server 搭建 Kubernetes， 只設定 type: LoadBalancer， 是否一定會取得可用的外部 IP？為什麼？**

**答案：** 不一定。

**type: LoadBalancer 只是在告訴 Kubernetes：**

「我希望有一個外部負載平衡入口。」

但不代表 Kubernetes 本身就具有提供外部 IP 的能力。

自行搭建 Kubernetes 時， 需要額外配置負載平衡器或相關基礎設施。

例如：

- MetalLB
- 支援 Service LoadBalancer 的網路實作
- 與 Kubernetes 整合的外部負載平衡設備

**如果沒有底層支援：**

```bash
kubectl get svc -n rag
```

**可能顯示：**

```text
NAME       TYPE           CLUSTER-IP    EXTERNAL-IP
frontend   LoadBalancer   10.96.0.20    <pending>
```

<a id="s6"></a>

## 情境 C：獨立撰寫 Service YAML（40 分）

### C-1. FastAPI Service

**需求：**

Name：fastapi-service  
Namespace：rag  
Type：ClusterIP  
Selector：app: fastapi  
Selector：environment: prod  
port：80  
targetPort：8000  
protocol：TCP

**完整 YAML：**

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
      protocol: TCP
```

### C-2. Frontend Service

**需求：**

Name：frontend-service  
Namespace：rag  
Type：NodePort  
Selector：app: frontend  
port：80  
targetPort：8080  
nodePort：30080

**完整 YAML：**

```yaml
apiVersion: v1
kind: Service
metadata:
  name: frontend-service
  namespace: rag
spec:
  type: NodePort
  selector:
    app: frontend
  ports:
    - port: 80
      targetPort: 8080
      nodePort: 30080
```

### C-3. Vector DB Headless Service

**需求：**

Name：vector-db-headless  
Namespace：rag 用法：Headless Service  
Selector：app: vector-db  
port：6333  
targetPort：6333

**完整 YAML：**

```yaml
apiVersion: v1
kind: Service
metadata:
  name: vector-db-headless
  namespace: rag
spec:
  type: ClusterIP
  clusterIP: None
  selector:
    app: vector-db
  ports:
    - port: 6333
      targetPort: 6333
```

**錯誤寫法：**

```yaml
spec:
  type: ClusterIP: None
```

**正確寫法：**

```yaml
spec:
  type: ClusterIP
  clusterIP: None
```

type 與 clusterIP 是不同的欄位。

**由於 type 預設為 ClusterIP， 也可以省略 type：**

```yaml
spec:
  clusterIP: None
  selector:
    app: vector-db
  ports:
    - port: 6333
      targetPort: 6333
```

### Service YAML 注意事項

1. apiVersion 使用 v1。
2. kind 使用 Service。
3. Service 不需要 replicas。
4. Service 不需要 Pod Template。
5. Service Selector 不需要 matchLabels。
6. ports 是 List，需要使用 "-"。
7. targetPort 必須符合應用程式的實際監聽 Port。
8. nodePort 是 NodePort Service 的額外入口設定。
9. Service 只能透過一般 Pod Selector 選擇同 Namespace 的 Pod。
10. Service Selector 的多個 Label 條件之間為 AND。

**Deployment Selector：**

```yaml
selector:
  matchLabels:
    app: fastapi
    environment: prod
```

**Service Selector：**

```yaml
selector:
  app: fastapi
  environment: prod
```

兩者 API Schema 不同， 所以 YAML 寫法不同。

<a id="s7"></a>

## 情境 D：故障排查與 kubectl（20 分）

假設 Frontend 無法呼叫 FastAPI， 但兩個 FastAPI Pod 都正常 Running、Ready， 而且 Label 正確。

FastAPI 程式實際監聽 8000 Port。

**錯誤 Service YAML：**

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
  ports:
    - port: 80
      targetPort: 9000
```

### D-1. 故障分析

**Q1：為什麼 Frontend 無法透過 Service 呼叫 FastAPI？**

**答案：**

FastAPI 實際監聽 8000， 但是 Service 將流量轉發至 Pod 的 9000 Port。

因此無法成功連線。

**Q2：應該修改哪個欄位？**

**答案：**

```yaml
targetPort: 8000
```

**修正：**

```yaml
ports:
  - port: 80
    targetPort: 8000
```

**Q3：修正 Service YAML 並執行 kubectl apply 後， 需要重新建立 FastAPI Pod 嗎？**

**答案：** 不需要。

因為修改的是 Service 流量轉發設定， 而不是 Deployment 的 Pod Template。

FastAPI 本身原本就已經正確監聽 8000。

### D-2. kubectl 操作

1. 查看所有 Service。

```bash
kubectl get service -n rag
```

**簡寫：**

```bash
kubectl get svc -n rag
```

2. 查看 fastapi-service 的詳細資訊。

```bash
kubectl describe service fastapi-service -n rag
```

**簡寫：**

```bash
kubectl describe svc fastapi-service -n rag
```

3. 查看 fastapi-service 對應的 EndpointSlice。

```bash
kubectl get endpointslices -n rag -l kubernetes.io/service-name=fastapi-service
```

4. 將自己電腦的 8080 Port 暫時轉發至 fastapi-service 的 80 Port，以便測試。

```bash
kubectl port-forward -n rag service/fastapi-service 8080:80
```

**之後在本機存取：**

```text
http://localhost:8080
```

**補充指令：**

```bash
# 查看所有 Namespace 的 Service
kubectl get svc -A

# 查看 Service 完整 YAML
kubectl get svc fastapi-service -n rag -o yaml

# 查看 Pod IP、Node 及 Labels
kubectl get pods -n rag -o wide --show-labels

# 查看符合 FastAPI Label 的 Pod
kubectl get pods -n rag -l app=fastapi

# 查看 EndpointSlice 完整 YAML
kubectl get endpointslices -n rag -l kubernetes.io/service-name=fastapi-service -o yaml

# 修改 Service
kubectl apply -f service.yaml

# 刪除 Service
kubectl delete svc fastapi-service -n rag
```

<a id="s8"></a>

## 額外問題 1：ClusterIP 是讓入口多一個進來呼叫 Pod 嗎？

**Q：ClusterIP 能讓入口多一個進來呼叫 Pod 嗎？ 但是會呼叫哪一個 Pod？**

**答案：**

是的。

更精確地說， ClusterIP 是讓多個 Pod 擁有一個共同且穩定的入口。

**假設有三個 FastAPI Pod：**

Pod 1：10.244.1.5:8000 Pod 2：10.244.1.6:8000 Pod 3：10.244.1.7:8000

**Service：**

fastapi-service  
ClusterIP：10.96.0.20  
port：80  
targetPort：8000

**原本 Frontend 需要自己指定 Pod：**

```text
http://10.244.1.5:8000
http://10.244.1.6:8000
http://10.244.1.7:8000
```

**有了 Service 後：**

```text
http://fastapi-service:80
```

即可呼叫 FastAPI。

**運作關係：**

```text
Frontend
    ↓
fastapi-service:80
    ↓
Kubernetes Service 網路轉發機制
    ├── FastAPI Pod 1:8000
    ├── FastAPI Pod 2:8000
    └── FastAPI Pod 3:8000
```

**Q：到底由誰決定呼叫哪個 Pod？**

**答案：**

由 Kubernetes 的 Service 網路轉發機制決定。

例如 kube-proxy 所建立的轉發規則， 或其他 CNI / eBPF Service 網路實作。

Service Selector 決定哪些 Pod 可以成為後端。

EndpointSlice Controller 更新後端資訊。

網路轉發機制負責選擇後端並傳送流量。

**簡化範例：**

第 1 條連線 → Pod 2 第 2 條連線 → Pod 1 第 3 條連線 → Pod 3 第 4 條連線 → Pod 2

**注意：**

實際分配方式依照網路實作與設定而定。

不保證每個 HTTP Request 都會重新選擇 Pod， 也不保證一定按照 Round Robin 順序分配。

同一條 TCP 連線通常會持續使用相同的後端。

Service 通常會將新的連線分配給可用的 Ready Pod。

<a id="s9"></a>

## 額外問題 2：為什麼 NodePort 跟 Worker Node 有關？

**Q：公司使用者為什麼使用：**

```text
http://192.168.1.101:30080
```

為什麼和 Worker Node 有關？

**答案：**

Worker Node 就是實際執行 Kubernetes Pod 的伺服器。

**假設公司有兩台 GPU Server：**

Worker Node 1： 192.168.1.101

Worker Node 2： 192.168.1.102

這兩台 Server 本身具有公司網路中的 IP。

但是 Kubernetes 裡面的 Pod 有自己的網路 IP。

**例如：**

FastAPI Pod 1： 10.244.1.5

FastAPI Pod 2： 10.244.2.8

公司電腦通常可以透過公司網路找到 Worker Node， 但不一定可以直接找到 Kubernetes 內部的 Pod IP。

因此 NodePort 提供一個 Node 層級的存取入口。

```text
公司使用者
    ↓
Worker Node IP:30080
    ↓
Kubernetes Service 轉發機制
    ↓
FastAPI Pod:8000
```

**NodePort YAML：**

```yaml
spec:
  type: NodePort
  selector:
    app: fastapi
  ports:
    - port: 80
      targetPort: 8000
      nodePort: 30080
```

**這份 YAML 代表：**

Node IP + 30080： 提供 Node 層級的入口。

Service IP + 80： 提供 Service 層級的入口。

Pod IP + 8000： 真正執行 FastAPI 的程式位置。

**注意：**

NodePort 並不是在每台 Node 上 建立一個新的 FastAPI Container。

它是讓 Kubernetes 的網路轉發機制 可以接收 Node IP + NodePort 的流量， 並轉發至符合條件的 Pod。

<a id="s10"></a>

## 額外問題 3：Node 1 沒有 Pod，為什麼還能連到 Node 2？

**假設：**

Worker Node 1： 192.168.1.101 沒有 FastAPI Pod

Worker Node 2： 192.168.1.102 具有 FastAPI Pod Pod  
IP：10.244.2.8  
Port：8000

**使用者：**

```text
http://192.168.1.101:30080
```

仍然可以呼叫 Node 2 的 FastAPI Pod。

**流量關係：**

```text
公司使用者
    ↓
Worker Node 1:30080
    ↓
跨 Node 網路轉發
    ↓
Worker Node 2
    ↓
FastAPI Pod 10.244.2.8:8000
```

**原因：**

Service 管理的後端不限制在同一台 Node。

**預設：**

```yaml
externalTrafficPolicy: Cluster
```

允許外部流量轉發至其他 Node 的可用 Pod。

**補充：**

```yaml
externalTrafficPolicy: Local
```

若使用 Local， 外部流量只會轉發至入口 Node 上的本地可用後端。

如果該 Node 沒有可用的本地 Pod， 則可能無法成功存取。

<a id="s11"></a>

## 額外問題 4：公司使用者為什麼不能直接存取 Pod IP？

**Q：怎麼知道誰無法存取 Kubernetes 內部的 Pod IP 或 ClusterIP？**

公司使用者不是也可以連到嗎？

**答案：**

可以，有可能。

Kubernetes 並沒有規定公司使用者 一定不能存取 Pod IP 或 ClusterIP。

真正決定能否連線的是網路設定， 不是使用者是不是公司員工。

**假設公司網路：**

192.168.1.0/24

**公司電腦：**

192.168.1.50

**Worker Node：**

192.168.1.101

**Kubernetes Pod IP：**

10.244.1.5

**Service ClusterIP：**

10.96.0.20

**公司電腦可能知道如何到達：**

192.168.1.101

**但不一定知道如何到達：**

10.244.1.5 10.96.0.20

這涉及 Routing（網路路由）。

**是否可以存取取決於：**

| 機制 | 作用 |
|----------------------------|------------------------|
| Routing | 是否有網路路徑 |
| Firewall | 是否允許封包通過 |
| CNI | Kubernetes 網路實作 |
| Service 網路轉發機制 | 如何處理 Service IP |
| NetworkPolicy | 控制 Pod 網路流量 |
| Application Authentication | 是否有應用程式使用權限 |

**如果公司有額外配置 Pod 網路路由， 而且防火牆允許， 公司使用者就有可能直接呼叫：**

```text
http://10.244.1.5:8000
```

ClusterIP 也可能透過額外網路配置提供外部存取， 但除了路由， 還需要適當的 Service 轉發機制支援。

**重要觀念：**

ClusterIP 預設主要提供 Cluster 內部存取。

但 ClusterIP 不是完整的安全隔離機制。

不能只因為使用 ClusterIP， 就認為外部使用者絕對無法連線。

### 如何實際測試？

**在 Windows PowerShell：**

# 測試 Pod IP Test-NetConnection 10.244.1.5 -Port 8000

# 測試 ClusterIP Test-NetConnection 10.96.0.20 -Port 80

# 測試 NodePort Test-NetConnection 192.168.1.101 -Port 30080

**結果：**

TcpTestSucceeded : True

表示 TCP 連線成功。

False 表示需要進一步排查。

**注意：**

TCP 連線成功不代表應用程式 API 一定正常， 也不代表已經取得應用程式的使用權限。

目前使用的 IP 都是假設範例， 尚未確認公司的實際網路配置。

<a id="s12"></a>

## 額外問題 5：如果全公司都能存取 Pod IP，Service 有什麼用？

**Q：在全公司都需要使用 RAG 系統的前提下， Service 這個功能有什麼用處？**

**答案：**

Service 的主要目的不是限制誰能存取， 而是提供穩定入口和後端流量分配。

**沒有 Service：**

公司員工 A → Pod 1 公司員工 B → Pod 2 公司員工 C → Pod 3

**問題：**

1. 員工必須知道 Pod IP。
2. Pod 被刪除重建後，IP 可能改變。
3. 新增 Pod 時，員工不知道有哪些新 Pod。
4. 流量可能集中在特定 Pod。
5. Rolling Update 時，舊 Pod 可能已經不存在。

**有 Service：**

```text
全公司員工
    ↓
統一服務入口
    ↓
Service
    ├── Pod 1
    ├── Pod 2
    └── Pod 3
```

**Pod 1 故障後：**

Deployment / ReplicaSet 建立新 Pod。

Service 的後端資訊更新。

使用者仍然呼叫相同的服務入口。

**例如：**

| 事件 | Pod IP | NodePort 入口 |
|--------------|--------------|------------------------|
| 初次部署 | 10.244.1.5 | 192.168.1.101:30080 |
| Pod 重建 | 10.244.1.8 | 192.168.1.101:30080 |
| 移至其他Node | 10.244.2.9 | 192.168.1.101:30080 |
| RollingUpdate| 10.244.2.15 | 192.168.1.101:30080 |

假設入口 Node 及網路正常， Service 入口可以保持不變。

**Deployment 與 Service 的差異：**

Deployment： 管理提供服務的 Pod 數量及版本。

ReplicaSet： 維持期望 Pod 數量。

HPA： 根據設定的指標調整期望副本數。

Service： 讓使用者透過固定入口存取後端 Pod。

**注意：**

Service 不會自行增加 Pod 數量。

Service 也不是根據每個 Pod 的 CPU 或 GPU 使用率， 即時找出最空閒的 Pod。

一般 Service 負載平衡是網路連線層級的分配。

對於 vLLM 等 GPU 推論服務， 未來可能需要更進階的請求排程機制。

<a id="s13"></a>

## 額外問題 6：如果全公司都可以連 ClusterIP，還需要 NodePort 嗎？

**Q：如果全公司都可以直接連到 ClusterIP， 還需要 NodePort 嗎？**

**答案：** 不一定。

**如果公司網路已經設定好， 所有需要使用服務的人都能正常存取：**

```text
http://10.96.0.20:80
```

那麼使用 ClusterIP 就可能足夠。

**不一定要額外提供：**

```text
http://192.168.1.101:30080
```

| 網路需求 | 適合方案 |
|----------------------------------|----------------------|
| 內部 Pod 呼叫其他 Pod 服務 | ClusterIP |
| 公司網路已經可以存取 ClusterIP | ClusterIP |
| 公司電腦只能存取 Node IP | NodePort |
| 需要穩定的外部負載平衡入口 | LoadBalancer |
| 需要網域名稱、HTTPS、HTTP 路由 | Ingress 或 Gateway |
| 需要取得個別 Pod IP | Headless Service |

選擇哪一種 Service Type， 取決於網路架構及應用程式需求。

不是所有 Service 都必須使用 NodePort。

<a id="s14"></a>

## 額外問題 7：Service 是屬於 NodePort 嗎？

**Q：不懂，Service 是屬於 NodePort？**

**答案：**

不是。

NodePort 是 Service 的其中一種類型。

Service 是 Kubernetes Resource。

NodePort 是 Service Type。

**一般 ClusterIP Service：**

```yaml
apiVersion: v1
kind: Service
metadata:
  name: fastapi-service
spec:
  type: ClusterIP
  selector:
    app: fastapi
  ports:
    - port: 80
      targetPort: 8000
```

**NodePort Service：**

```yaml
apiVersion: v1
kind: Service
metadata:
  name: fastapi-service
spec:
  type: NodePort
  selector:
    app: fastapi
  ports:
    - port: 80
      targetPort: 8000
      nodePort: 30080
```

兩者的 kind 都是 Service。

**差異只是：**

```yaml
type: ClusterIP
```

**或者：**

```yaml
type: NodePort
```

**ClusterIP：**

```text
Frontend
Pod
    ↓
ClusterIP:80
    ↓
FastAPI Pod:8000
```

**NodePort：**

```text
公司使用者 → Node IP:30080
                         ↓
Frontend Pod → ClusterIP:80
                         ↓
                  FastAPI Pods
```

上圖表示兩種入口共用同一組後端， 不代表實際封包一定經過 ClusterIP 再到 Pod。

**最重要的觀念：**

```text
NodePort = ClusterIP 功能 + Node IP 存取入口。
```

設定 NodePort 時， 不需要另外建立 ClusterIP Service。

同一個 NodePort Service 已經具有 ClusterIP。

<a id="s15"></a>

## 額外問題 8：為什麼可以使用 Service Name 呼叫？

**Q：為什麼以下網址可以存取 FastAPI？**

```text
http://fastapi-service:80
```

不是應該要使用 IP 嗎？

**答案：**

Kubernetes 內部具有 DNS 服務， 通常由 CoreDNS 提供。

CoreDNS 就像 Kubernetes 內部的電話簿。

**假設：**

Service  
Name：fastapi-service  
Namespace：rag  
ClusterIP：10.96.0.20

**Frontend 查詢：**

fastapi-service

**DNS 回傳：**

10.96.0.20

**Frontend 再呼叫：**

10.96.0.20:80

**注意：**

CoreDNS 負責解析名稱。

CoreDNS 不負責轉發實際 HTTP 流量。

**同 Namespace 時：**

```text
http://fastapi-service:80
```

**跨 Namespace 時：**

```text
http://fastapi-service.rag:80
```

**完整 DNS 名稱：**

```text
http://fastapi-service.rag.svc.cluster.local:80
```

其中 cluster.local 是常見的預設 Cluster Domain， 也可能由 Cluster 管理者修改。

**Python 程式建議：**

```python
FASTAPI_URL = "http://fastapi-service:80"
```

**不建議直接寫死 Pod IP：**

```python
FASTAPI_URL = "http://10.244.1.5:8000"
```

**原因：**

Pod IP 可能改變， Service DNS 名稱則可以保持穩定。

<a id="s16"></a>

## 額外問題 9：rag.company.com 是從哪裡設定的？

**Q：rag.company.com 從哪設定？**

**答案：**

rag.company.com 不是 Kubernetes 自動產生的。

需要額外設定 DNS， 以及視架構需求配置 Ingress、Gateway 或 Reverse Proxy。

**通常涉及兩個主要設定：**

1. 公司 DNS。
2. Kubernetes Ingress 或 Gateway。

### 第一個設定：公司 DNS

**假設公司網管人員設定：**

Type：A Record  
Name：rag.company.com  
IP：192.168.1.200

**代表：**

rag.company.com → 192.168.1.200

**公司使用者在瀏覽器輸入：**

```text
http://rag.company.com
```

**電腦會先透過 DNS 找到：**

192.168.1.200

然後再發送 HTTP Request。

公司 DNS 通常由公司 IT 或網管人員管理。

不是只在 Kubernetes Service YAML 中設定。

### 第二個設定：Ingress

**Ingress 定義：**

收到哪個網域或路徑的 HTTP Request， 應該送往哪一個 Service。

**Ingress YAML：**

```yaml
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: rag-ingress
  namespace: rag
spec:
  rules:
    - host: rag.company.com
      http:
        paths:
          - path: /
            pathType: Prefix
            backend:
              service:
                name: frontend-service
                port:
                  number: 80
```

**設定含義：**

```yaml
host: rag.company.com
```

```text
代表匹配這個網域的 HTTP Request。
backend:
service:
  name: frontend-service
  port:

 number: 80
```

代表將符合條件的 HTTP Request 送往 frontend-service 的 80 Port。

**注意：**

只有 Ingress YAML 不夠。

Cluster 必須安裝相應的 Ingress Controller， 並依實際環境設定 IngressClass、 Controller 入口及網路存取方式。

如果使用 HTTPS， 還需要設定 TLS 憑證。

### 完整運作流程

**公司使用者輸入：**

rag.company.com

第一步：DNS 解析

```text
rag.company.com
    ↓
192.168.1.200
```

第二步：發送 HTTP Request

```text
公司使用者
    ↓
192.168.1.200
    ↓
Ingress Controller
    ↓
依照 Host 及 Path 選擇後端
    ↓
frontend-service:80
    ↓
Frontend Pods:8080
```

**注意：**

這是邏輯路由架構。

部分 Ingress Controller 可能直接將流量送到 Service 對應的後端 Pod， 而不是實際經過 Service 的 ClusterIP。

### 同一個 IP 可以有多個網域嗎？

可以。

**例如：**

```text
rag.company.com     → 192.168.1.200
chat.company.com    → 192.168.1.200
monitor.company.com → 192.168.1.200
```

三個不同的網址， 可以使用相同的 Ingress Controller 入口。

```text
Ingress Controller
    ├──
rag.company.com     → RAG Service
    ├──
chat.company.com    → Chatbot Service
    └──
monitor.company.com → Grafana Service
```

### 如果沒有 Ingress，只有 NodePort 呢？

**假設：**

Worker Node  
IP：192.168.1.101  
NodePort：30080

**公司 DNS 可以設定：**

rag.company.com → 192.168.1.101

**原本使用：**

```text
http://192.168.1.101:30080
```

**設定 DNS 後可以使用：**

```text
http://rag.company.com:30080
```

但是 DNS 不負責轉換 Port。

**如果希望直接使用：**

```text
https://rag.company.com
```

通常需要 Ingress、Gateway 或 Reverse Proxy， 在 HTTPS 預設 Port 443 接收請求， 並設定 TLS 憑證。

### 公司 DNS 與 CoreDNS 差異

| 項目 | 公司 DNS | Kubernetes CoreDNS |
|----------|-----------------|--------------------|
| 用途 | 公司網域解析 | K8s 內部名稱解析 |
| 網域範例 | rag.company.com | fastapi-service |
| 回傳 IP | 對外入口 IP | Service / Pod IP |
| 管理者 | 公司 IT / 網管 | K8s 管理者 |

兩者都是 DNS， 但服務對象及管理範圍通常不同。

<a id="s17"></a>

## 額外問題 10：ClusterIP 與 Headless Service 怎麼選？

**Q：FastAPI 呼叫 PostgreSQL， 為什麼使用 ClusterIP，而不是 Headless Service？**

**答案：**

需要根據目的選擇，而不是根據應用程式種類。

**情境一：**

FastAPI 只想存取單一 PostgreSQL 資料庫， 不需要知道資料庫 Pod 的實際 IP。

**使用：**

ClusterIP

```text
FastAPI
    ↓
postgres-service:5432
    ↓
PostgreSQL Pod
```

**情境二：**

Vector DB 有三個成員， 每個成員需要找到其他成員的實際位置。

**使用：**

Headless Service

```text
vector-db-headless
    ├── vector-db-0 Pod IP
    ├── vector-db-1 Pod IP
    └── vector-db-2 Pod IP
```

| 項目 | ClusterIP | Headless Service |
|------------------|----------------|------------------|
| DNS 名稱 | 有 | 有 |
| 虛擬 Service IP | 有 | 無 |
| DNS 回傳 | Service IP | Pod IP |
| 一般服務負載平衡 | 有 | 無 |
| 適合 API 呼叫 | 是 | 視需求 |
| 適合成員探索 | 通常不是 | 是 |

不是 StatefulSet 就只能使用 Headless Service。

**同一個 StatefulSet 可以同時搭配：**

ClusterIP Service： 提供應用程式固定存取入口。

Headless Service： 提供資料庫成員探索及個別 Pod DNS。

**注意：**

如果 PostgreSQL 具有 Primary 與 Replica， 不能單純將所有資料庫 Pod 混在同一個 Service 中， 就認為可以正確處理讀寫流量。

需要依照 Primary、Replica 的角色， 設計對應的 Service 或使用資料庫管理工具。

<a id="s18"></a>

## 額外問題 11：EndpointSlice 是什麼？

EndpointSlice 是 Kubernetes 用來記錄 Service 後端 Endpoint 資訊的資源。

**假設：**

Service Name：fastapi-service

**Selector：**

```yaml
app: fastapi
```

**符合條件的 Pod：**

10.244.1.5:8000 10.244.2.8:8000

**EndpointSlice 會記錄類似：**

```yaml
addresses:
  - 10.244.1.5
conditions:
  ready: true
```

以及其他 Endpoint 和 Port 資訊。

**當 Pod 發生改變時：**

Pod 新增 Pod 被刪除 Pod IP 改變 Pod Ready 狀態改變

EndpointSlice Controller 會更新後端資訊。

kube-proxy 或其他 Service 網路實作， 根據最新的後端資訊調整流量轉發規則。

**查詢指令：**

```bash
kubectl get endpointslices -n rag -l kubernetes.io/service-name=fastapi-service
```

**詳細資訊：**

```bash
kubectl get endpointslices -n rag -l kubernetes.io/service-name=fastapi-service -o yaml
```

**排查重點：**

1. EndpointSlice 是否存在？
2. 是否具有後端 Pod IP？
3. 後端 Pod 是否 Ready？
4. Port 是否符合應用程式監聽 Port？

**如果沒有 Endpoint：**

可能是 Selector 錯誤， 或沒有符合條件的 Pod。

**如果有 Endpoint 但不能連線：**

可能是 targetPort 錯誤、 程式未正常監聽、 NetworkPolicy 或其他網路問題。

<a id="s19"></a>

## 額外問題 12：kubectl port-forward 是什麼？

port-forward 是建立一條暫時的本機連線通道， 讓自己的電腦可以測試 Kubernetes 內部服務。

**例如：**

```bash
kubectl port-forward -n rag service/fastapi-service 8080:80
```

**代表：**

本機  
Port：8080 Service  
Port：80

**Service：**

```yaml
port: 80 targetPort: 8000
```

**邏輯運作：**

```text
自己的電腦 localhost:8080
    ↓
kubectl port-forward
    ↓
Service 選出的後端
Pod
    ↓
FastAPI Pod:8000
```

**之後可以在自己電腦呼叫：**

```text
http://localhost:8080
```

不需要將 Service 修改成 NodePort。

**注意：**

port-forward 指令會持續執行， 直到手動停止或連線中斷。

按 Ctrl+C 可以停止。

預設主要監聽本機 localhost。

透過 Service 執行 port-forward 時， kubectl 會選擇一個後端 Pod 並建立通道。

這不等於測試 Service ClusterIP 的正常負載平衡路徑。

如果被選中的 Pod 終止， port-forward 通道也可能中斷。

<a id="s20"></a>

## 額外問題 13：未來公司的 RAG 系統應該如何設計？

假設全公司都需要使用 RAG。

**但公司員工不需要直接呼叫：**

- Embedding Model
- vLLM
- PostgreSQL
- Vector DB

**比較常見的架構是：**

```text
全公司使用者
    ↓
https://rag.company.com
    ↓
Ingress / Gateway
    ↓
Frontend
Service
    ↓
Frontend Pods
    ↓
FastAPI
Service
    ↓
FastAPI Pods
    │
    ├── Embedding Service
    │       ↓
    │   Embedding Pods
    │
    ├── vLLM Service
    │       ↓
    │   vLLM GPU Pods
    │
    ├── Vector DB Service
    │       ↓
    │   Vector DB Pods
    │
    └── PostgreSQL Service
            ↓
        PostgreSQL Pods
```

上述 Frontend 呼叫 FastAPI 的方式， 假設 Frontend 具有伺服器端代理或後端呼叫能力。

如果 Frontend 是純 React / Vue 等瀏覽器端程式， 通常需要透過 Ingress / Gateway 提供 API 路由， 而不能直接依賴 Kubernetes 內部 DNS。

**建議 Service 類型：**

| RAG 元件 | Service 類型 |
|---------------------|-----------------------------|
| Frontend | ClusterIP，搭配 Ingress |
| Frontend 測試環境 | NodePort |
| FastAPI | ClusterIP |
| Embedding Model | ClusterIP |
| vLLM | ClusterIP |
| PostgreSQL | ClusterIP |
| Vector DB API | ClusterIP |
| Vector DB 成員探索 | Headless Service |
| 外部統一入口 | Ingress / Gateway + LB 等 |

不需要將每個應用程式都設成 NodePort。

外部使用者通常只需要存取 Frontend 及必要的 API。

其他應用程式透過 Kubernetes 內部網路通訊。

**注意：**

上述為架構建議，不代表只使用 ClusterIP 就可以完全阻止員工直接存取後端。

**如果需要嚴格限制存取， 應該另外配置：**

- Firewall
- NetworkPolicy
- 身分驗證
- 應用程式權限管理
- TLS / HTTPS

<a id="s21"></a>

## 本題核心觀念總整理

1. Service 是 Kubernetes 資源。
2. ClusterIP、NodePort、LoadBalancer 是 Service Type。
3. Headless Service 是透過 clusterIP: None 設定。
4. Service 透過 Pod Label 選擇後端 Pod。
5. Service 不負責建立 Pod。
6. Service 提供固定的存取入口。
7. Service 可以將連線分配給可用的後端 Pod。
8. Pod IP 改變時，Service 入口可以保持不變。
9. Service Name 可以透過 CoreDNS 解析。
10. 一般 ClusterIP Service 的 DNS 回傳 Service IP。
11. Headless Service 的 DNS 回傳後端 Pod IP。
12. NodePort 保留 ClusterIP 的功能， 並增加 Node IP + Port 的存取入口。
13. NodePort 可以跨 Node 轉發流量， 前提是使用適當的流量策略與網路設定。
14. NodePort 的入口 Node 不一定是執行 Pod 的 Node。
15. LoadBalancer 需要底層基礎設施支援。
16. containerPort 是 Container Port 的宣告。
17. port 是 Service 自己的存取 Port。
18. targetPort 是 Service 轉發至後端的 Port。
19. nodePort 是 Node 層級的服務入口 Port。
20. targetPort 必須符合程式實際監聽的 Port。
21. 修改 Service 不需要重新建立 Deployment 的 Pod。
22. EndpointSlice 記錄 Service 後端資訊。
23. port-forward 可以暫時從本機測試 Cluster 內部服務。
24. 能不能存取 Pod IP 或 ClusterIP， 取決於路由、防火牆及網路實作。
25. ClusterIP 不是完整的安全隔離機制。
26. 即使全公司都能存取 Pod IP， Service 仍然具有穩定入口和流量分配的價值。
27. 如果全公司已經能正常存取 ClusterIP， 不一定需要 NodePort。
28. 公司 DNS 負責解析 rag.company.com 等外部網域。
29. CoreDNS 負責 Kubernetes 內部名稱解析。
30. Ingress 定義 HTTP Host、Path 與後端服務的路由關係。
31. Ingress Controller 實際執行 HTTP 流量路由。
32. DNS 不負責轉換 Port，也不負責轉發 HTTP 流量。
33. Service 不一定平均分配每一個 HTTP Request。
34. Service 不會自動增加 Pod 數量。
35. Service Selector 不需要 matchLabels。
36. Service 的 ports 是 List，需要使用 "-"。

<a id="s22"></a>

## 最重要的元件分工

| 元件 | 負責什麼 |
|--------------------------|--------------------------|
| Deployment | 部署與版本管理 |
| ReplicaSet | 維持 Pod 數量 |
| Scheduler | 選擇 Pod 所在 Node |
| Kubelet | 確保 Node 上的 Pod 運作 |
| Service | 提供穩定服務入口 |
| EndpointSlice Controller | 更新服務後端資訊 |
| kube-proxy 或替代實作 | Service 網路轉發 |
| CoreDNS | Kubernetes 內部 DNS 解析 |
| 公司 DNS | 公司網域名稱解析 |
| Ingress | 定義 HTTP 路由規則 |
| Ingress Controller | 執行 HTTP 路由 |
| LoadBalancer | 提供外部負載平衡入口 |
| NetworkPolicy | 控制 Pod 網路流量 |
| Pod | 實際執行應用程式 |

<a id="s23"></a>

## 課程進度

第二階段：YAML 與 kubectl

```text
第 1 題：YAML 基本結構




已完成 第 2 題：Pod YAML 撰寫




已完成 第 3 題：Deployment YAML 撰寫

  已完成 第 4 題：Labels 與 Selector


 已完成（99分） 第 5 題：Service YAML 撰寫


  已完成（100分） 第 6 題：ConfigMap 與 Secret


下一題 第 7 題：Storage 與 StatefulSet 第 8 題：Job、CronJob、DaemonSet 第 9 題：Probe 與部署更新機制 第10 題：完整 FastAPI 部署實戰
```

目前進度：5 / 10 完成比例：50%

**備註：**

目前為手寫 YAML、kubectl 指令及觀念驗收， 尚未於實際 Kubernetes Cluster 執行部署驗證。

Routing、CNI、MetalLB、Ingress、Gateway、 Firewall、NetworkPolicy 及完整網路架構， 會在第四階段「網路」進一步實作。
