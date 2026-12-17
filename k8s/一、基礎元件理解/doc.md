# Kubernetes 基礎元件與 RAG 架構

**閱讀順序**　先了解叢集如何調度 Pod，再看網路、擴縮與儲存，最後用 RAG 系統整合各元件。

## 1. Docker Compose vs. Kubernetes

**既然 Docker Compose 也能在三台 Server 上分別部署 Container，為什麼還需要 Kubernetes？Kubernetes 解決了什麼 Docker Compose 沒有內建解決的問題？**

Docker Compose 缺乏跨 Server 的中央管理機制。Kubernetes 可以將多台 Server 組成 Cluster，統一做資源調度、負載平衡和自動擴展。當 API 呼叫量增加時，Kubernetes 可以自動增加 Pod，把新 Pod 部署到有足夠資源的 Server，並將 API 流量分配給不同的 Pod。

## 2. Cluster、Node、Pod、Container

**整個 Cluster 明明還有 8 GB RAM 可分配，新 Pod 的 Memory Request 只需要 6 GB。Kubernetes 能不能成功部署這個 Pod？為什麼？**

即使 Cluster 合計還有 8 GB 可用，仍需要有一台 Node 能單獨提供這個 Pod 所需的 6 GB，才有機會部署。Kubernetes 能統一管理多台 Server 的硬體資源，但單一 Pod 的記憶體需求要由排到的那台 Node 滿足。

## 3. Control Plane、Worker Node

假設有四台 Server 組成一個 Kubernetes Cluster，包含 1 台 Control Plane 和 3 台 Worker Node。

### 情境 A｜Server 1（Control Plane）故障

**原本正在運作的 API Pod 還能繼續提供服務嗎？**

可以。每個 Worker Node 會繼續執行和管理原本的 Container。Control Plane 故障時，原本在 Worker Node 上運作的 Container 可以繼續跑。

**Kubernetes 還能自動新增 Pod 嗎？**

不行。這個情境只有一台 Control Plane，新增與調度 Pod 需要它的功能。

### 情境 B｜Server 2（Worker Node）故障

**原本部署在 Server 2 的 API Pod 1 會怎麼樣？裡面的 Container 還能運作嗎？**

Pod 和裡面的 Container 會隨故障的 Worker Node 停止提供服務。

**Kubernetes 如何恢復 API 服務的副本數量？**

假如其餘 Worker Node 的資源足夠，Kubernetes 會在可用的 Worker Node 上建立替代 Pod，補回 API 服務的副本。

## 4. Deployment、ReplicaSet

### 情境 A｜Pod 故障

假設 Pod 2 被意外刪除，目前只剩兩個 Pod。

**哪個 Kubernetes 元件負責發現 Pod 數量不足，並建立新的 Pod？**

ReplicaSet。

**哪個元件負責決定新 Pod 要部署在哪台 Server？**

Scheduler。

### 情境 B｜API 流量爆量

原本 3 個 Pod 已經無法負荷大量 API 呼叫，需要增加到 10 個 Pod。

**ReplicaSet 會自己判斷流量太大，並增加 Pod 數量嗎？**

由 HPA 根據監控指標判斷是否需要擴展。

**需要搭配哪個 Kubernetes 元件才能自動擴展？**

HPA（Horizontal Pod Autoscaler）。

#### 照片中的另一組擴展範例｜從 3 個 Pod 增到 8 個

1. HPA 偵測到負載過高，判斷需要 8 個 Pod。
2. Deployment 的期望副本數被調整為 8。
3. ReplicaSet 發現少了 5 個 Pod，負責建立。
4. Scheduler 決定新增的 5 個 Pod 要放在哪些 Server。
5. Service 將 API 流量分配給可用的 Pod。

### 情境 C｜版本更新

現在修改了 FastAPI 的程式碼，並建立新版 Image。

**應該修改 Deployment、ReplicaSet，還是直接修改 Pod？**

修改 Deployment。

**為什麼正式環境通常使用 Deployment，而非直接建立 ReplicaSet？**

Deployment 提供版本管理、滾動更新和回滾功能。

## 5. Service、Ingress、網路架構

### 情境 A｜Service 的用途

每個 Pod 都有自己的 IP，理論上可以直接透過 IP 呼叫 API。

**為什麼還需要 Service？**

Service 提供負載平衡與固定的存取入口，避免 Pod IP 改變時，使用者必須跟著修改呼叫方式。

**如果 Pod 2 故障，ReplicaSet 建立了一個新 Pod，IP 也變了，使用者需要修改 API 呼叫網址嗎？**

不用，Service 的存取入口維持原樣。

### 情境 B｜Ingress 的用途

假設系統有兩個服務。

| 網址 | 對應服務 |
| --- | --- |
| https://rag.example.com/api/search | FastAPI Service |
| https://rag.example.com/web | Frontend Service |

**Ingress 和 Service 的用途有什麼不同？**

Ingress 定義請求要依照什麼路由規則導向對應的 Service。Service 再將流量分配到可用的 Pod。

**Ingress 在這裡負責什麼工作？**

定義路由規則，讓不同網址路徑的請求進到對應的服務。

### 情境 C｜NGINX 與 Kubernetes

NGINX 可以作為反向代理及負載平衡器。

**既然 Kubernetes 已經有 Service 負責負載平衡，為什麼還可能需要 NGINX Ingress Controller？**

NGINX Ingress Controller 負責執行 Ingress 的路由規則。

## 6. HPA、自動擴展、資源調度

### 情境 A｜API 流量爆量

突然有大量使用者呼叫 API，HPA 根據監控指標判斷需要增加到 10 個 Pod。

**目前有 4 個 Pod，哪個元件負責建立剩餘的 6 個 Pod？**

ReplicaSet。

**哪個元件負責決定新 Pod 要部署在哪台 Node？**

Scheduler。

**目前兩台 Node 的剩餘 CPU 資源，足夠讓全部 10 個 Pod 運作嗎？**

依照片中的情境，最多只能運作 8 個 Pod。

**資源不足時，無法部署的 Pod 會怎麼樣？**

Pod 會處於 Pending，等待調度。

### 情境 B｜新增 Server

為了解決資源不足的問題，你新增一台有 8 Core 可分配 CPU 的 Server，並將它加入 Cluster。

**需要手動指定哪些 API Pod 要部署到新 Server 嗎？**

不用，Scheduler 會決定。

**哪個元件會處理原本因資源不足而無法部署的 Pod？**

Scheduler。

### 情境 C｜流量下降

到了晚上，使用者都下班了，API 的平均 CPU 使用率大幅降低。

**HPA 會如何調整 Pod 數量？**

根據負載逐步縮減。

**Pod 數量可以自動減少到 0 個嗎？**

照片中的設定最低為 2 個 Pod。

**被移除的 Pod 原本占用的 CPU 和 RAM，可以提供給其他服務使用嗎？**

可以。

## 7. ConfigMap、Secret

### 情境 A｜ConfigMap 的用途

假設你想將 `LOG_LEVEL` 從 INFO 改成 DEBUG。

**ConfigMap 的主要用途是什麼？**

存放一般設定，讓程式與設定分離。

**修改這個設定，需要重新 Build Docker Image 嗎？**

不需要。依設定的注入方式，決定要重建 Pod，還是等待掛載檔案同步。

**為什麼不直接將這些設定寫死在 Image 裡？**

寫死會使每個 Image 的設定固定。把設定抽出來，可以增加部署彈性。

### 情境 B｜Secret 的用途

你的 FastAPI 需要使用資料庫密碼及 LLM API Key。

**為什麼需要 Secret？**

Secret 用來存放較機密的設定，例如資料庫密碼和 API Key。

**Secret 和 ConfigMap 的主要差異是什麼？**

Secret 用於機密資料，ConfigMap 用於一般設定。

**使用 Secret 就代表密碼一定有加密、完全安全嗎？**

單靠使用 Secret，無法保證資料已加密或完全安全。

### 情境 C｜不同環境的部署

假設開發環境與正式環境使用不同的設定。

**能否使用完全相同的 Docker Image 部署到兩個環境？**

可以。

**如何透過 ConfigMap 和 Secret 達成？**

使用同一個 Image，依環境套用對應的 ConfigMap 和 Secret。

## 8. Volume、PV、PVC

### 情境 A｜Pod 故障與資料遺失

假設沒有設定任何 Volume，所有 Embedding 資料都儲存在 Container 的可寫入檔案系統中。

**如果 Pod 被刪除，ReplicaSet 重新建立一個 Pod，原本的 100 萬筆 Embedding 資料還會存在嗎？**

會遺失。

**ReplicaSet 能夠恢復 Pod 數量，是否也能恢復原本的資料？**

原本的資料隨著 Pod 刪除而消失。ReplicaSet 負責補回 Pod 數量。

**Volume 的主要用途是什麼？**

提供可掛載的儲存空間。

### 情境 B｜跨 Server 的資料存取

假設 Vector DB 原本部署在 Node 1，並使用 Node 1 的本機硬碟儲存資料。後來 Node 1 故障，Kubernetes 嘗試在 Node 2 建立新的 Vector DB Pod。

**Node 2 能直接取得 Node 1 本機硬碟中的資料嗎？**

Node 2 無法直接讀取 Node 1 的本機硬碟。

**如果希望不同 Node 上重建的 Pod 都能取得原本的資料，應該如何設計儲存架構？**

使用可跨 Node 存取的儲存空間。

### 情境 C｜PV 與 PVC

**PV 和 PVC 分別有什麼用途？**

PVC 提出需要多少容量及存取模式。PV 代表實際的儲存空間。

**為什麼 Pod 透過 PVC 申請儲存空間？**

Pod 引用 PVC，由 Kubernetes 依照需求綁定合適的 PV，或透過 StorageClass 動態配置。

**如果 Pod 被刪除，但 PVC 和對應的 PV 都保留，原本的資料是否可以保留？**

可以。

| 名稱 | 用途 |
| --- | --- |
| PVC（PersistentVolumeClaim） | 向 Kubernetes 提出儲存需求，例如容量及存取模式 |
| PV（PersistentVolume） | 實際分配到的儲存資源 |
| StorageClass | 定義儲存空間的類型，以及如何供應這些空間 |

## 9. StatefulSet、DaemonSet、Job、CronJob

### 情境 A｜StatefulSet

假設 Vector DB 需要 3 個 Pod，每個 Pod 都需要固定的名稱，以及各自獨立的持久化儲存空間。

**StatefulSet 和 Deployment 的主要差異是什麼？**

Deployment 維持指定的 Pod 數量。StatefulSet 也維持 Pod 數量，並為每個 Pod 保留固定的身分。

**為什麼資料庫可能比較適合使用 StatefulSet？**

資料庫成員需要透過固定名稱互相連線。

**如果 `vector-db-1` 被刪除，StatefulSet 重新建立 Pod 後，它的名稱和原本的 PVC 可以維持相同嗎？**

可以。

### 情境 B｜DaemonSet

假設公司有 3 台 Worker Node，每台都需要執行一個 Monitoring Agent，負責蒐集該 Node 的 CPU、RAM、GPU 使用率。

**DaemonSet 的主要用途是什麼？**

在每台符合條件的 Node 上部署一個 Pod。

**如果使用 Deployment 並設定 replicas: 3，能保證每台 Node 都有一個 Monitoring Agent 嗎？**

無法保證。

**如果新增第 4 台符合條件的 Worker Node，DaemonSet 會如何處理？**

會在新 Node 上部署一個相同的 Monitoring Agent Pod。

### 情境 C｜Job

假設需要將 100 萬筆文件轉換成 Embedding，全部處理完成後就不需要繼續執行程式。

**Job 的主要用途是什麼？**

執行任務直到完成，完成後釋放執行資源。

**為什麼這種一次性任務不適合使用 Deployment？**

Deployment 的用途是維持服務持續運作。這個任務處理完所有文件就可以結束。

**如果 Job 的 Pod 執行到一半發生故障，Kubernetes 可以重新嘗試執行任務嗎？**

可以。

### 情境 D｜CronJob

假設希望每天凌晨 2 點自動備份 Vector DB。

**CronJob 和 Job 的主要差異是什麼？**

CronJob 依排程定時建立 Job。

**CronJob 會直接建立 Pod，還是先建立 Job？**

CronJob 先建立 Job，再由 Job 管理執行任務的 Pod。

**每天備份完成後，備份程式還需要一直執行嗎？**

不需要。

### 情境 E｜綜合應用

請為下列服務選擇最適合的 Kubernetes 元件。

| 服務需求 | 元件 |
| --- | --- |
| FastAPI 持續提供 API | Deployment |
| Vector DB 需要固定身分與獨立 PVC | StatefulSet |
| 每台 Node 都需要 GPU 監控程式 | DaemonSet |
| 一次性文件 Embedding 處理 | Job |
| 每天定時備份資料庫 | CronJob |

## 10. 完整 RAG 系統的 Kubernetes 架構設計

### 情境 A｜Workload 選擇（20 分）

| 服務或工作 | Workload | 原筆記的選擇理由 |
| --- | --- | --- |
| Frontend | Deployment | Pod 可以任意替換 |
| FastAPI | Deployment | Pod 可以任意替換 |
| Embedding Worker | Job | 一次性任務 |
| Embedding Model | Deployment | Pod 可以任意替換 |
| LLM（vLLM） | Deployment | Pod 可以任意替換 |
| Vector DB | StatefulSet | 多個實例，需要固定的 Pod 名稱 |
| PostgreSQL（單一實例） | Deployment | Pod 可以任意替換 |
| Monitoring Agent | DaemonSet | 每台 Node 都需要一個 |
| Document Worker | Job | 一次性任務 |
| Backup Worker | CronJob | 定時備份 |

### 情境 B｜網路與服務通訊（15 分）

**1. 公司使用者需要透過 rag.company.com 存取系統，應該使用什麼元件管理入口及路由？**

Ingress。

**2. FastAPI 有多個 Pod，且 Pod IP 隨時可能改變，Frontend 應該如何連線至 FastAPI？**

使用 FastAPI 的 Service。

**3. FastAPI 如何連線到 Embedding Model、vLLM、Vector DB？**

透過各自的 ClusterIP Service DNS 名稱連線。

**4. Vector DB 的 3 個成員需要互相找到對方，應該使用什麼類型的 Service？**

Headless Service。

### 情境 C｜自動擴展與 GPU 資源調度（20 分）

**1. 如果 FastAPI 流量突然增加，希望 Pod 數量從 2 個自動增加到最多 20 個，需要什麼元件？**

HPA。

**2. HPA 如何與 Deployment、ReplicaSet、Scheduler、Kubelet 配合？**

HPA 根據監控指標決定副本數，調整 Deployment 的期望副本數。Deployment 更新 ReplicaSet 的期望副本數，由 ReplicaSet 建立所需的 Pod。Scheduler 選擇 Pod 要部署的 Node，再由該 Node 的 Kubelet 負責執行。

**3. 目前運行 2 個 Embedding Pod 和 1 個 vLLM Pod，4 張 GPU 都已成功分配。此時再增加 1 個需要 1 張 GPU 的 Embedding Pod，會發生什麼事？**

新增的 Pod 會處於 Pending，等待可用的 GPU 資源。

**4. 如果 Node 3 和 Node 4 各只剩 1 張 GPU，需要 2 張 GPU 的 vLLM Pod 能使用不同 Node 上的 GPU 來啟動嗎？為什麼？**

不行。單一 Pod 會被調度到一台 Node，該 Node 必須同時有 2 張可分配的 GPU。

**5. 當新增一台具有 GPU 的 Worker Node，原本無法被調度的 Pod 有機會重新被調度嗎？**

可以。

### 情境 D｜資料持久化與故障恢復（20 分）

**1. 如何透過 PV、PVC、StorageClass 滿足儲存需求？三者各自負責什麼？**

PVC 提出儲存空間需求，PV 代表實際的儲存空間，StorageClass 定義儲存類型及供應方式。

**2. 如果 `vector-db-1` 被刪除，如何讓新 Pod 維持原本的名稱及儲存資料？**

使用 StatefulSet，讓重建的 Pod 保留原本的名稱並重新掛載對應的儲存空間。

**3. 如果整台 Worker Node 故障，如何讓其他 Node 上重新建立的資料庫 Pod 取得原本的資料？**

使用支援跨 Node 存取的網路儲存，搭配 PV 和 PVC。

**4. 使用 StatefulSet 和 PV 之後，還需要備份資料庫嗎？為什麼？**

仍然需要。即使 Pod、Node 和 PV 都正常，也可能發生資料遺失。

### 情境 E｜設定管理與版本更新（15 分）

**1. 哪些設定應該放在 ConfigMap？哪些應該放在 Secret？**

一般設定放在 ConfigMap。DB_PASSWORD、LLM_API_KEY 放在 Secret。

**2. 如何讓相同的 Docker Image 部署到 DEV 和 PROD，卻使用不同的設定？**

在兩個環境各自使用對應的 ConfigMap 和 Secret。

**3. 如果修改透過環境變數注入的 DB_PASSWORD，是否需要重新 Build Image？如何讓新設定生效？**

密碼由環境變數注入，因此可以沿用原 Image，重新建立 Pod 讓新設定生效。

**4. 如果 FastAPI 要從 Image V1 升級成 Image V2，希望盡量不中斷服務，應該使用哪個元件及更新機制？**

使用 Deployment 的滾動更新（Rolling Update）。

**5. 如果 V2 發生錯誤，如何回到 V1？**

使用 `rollout undo` 回滾。

### 情境 F｜整體故障分析（10 分）

| 元件 | 在這個架構中的職責 |
| --- | --- |
| Deployment | 維持期望的部署狀態，管理版本更新與回滾 |
| ReplicaSet | 建立缺少的 Pod，補回所需副本 |
| Scheduler | 決定 Pod 要部署在哪台 Node |
| Kubelet | 在所屬 Node 上執行與管理 Pod |
| Service | 提供固定存取入口，讓新增的 Pod 也能被呼叫到 |
| HPA（假設已配置） | vLLM 流量增加時，依監控指標判斷是否增加 Deployment 的副本數 |
| StatefulSet | 讓重建的 Vector DB Pod 保留對應的固定名稱 |
| PVC／PV | 單純刪除 Pod 時，已持久化的資料仍可保留。新 Pod 可重新掛載原有儲存，由 Vector DB 進行資料恢復 |
| DaemonSet | 在每台符合條件的 Node 上部署同類型的 Pod，例如 GPU 監控程式 |
