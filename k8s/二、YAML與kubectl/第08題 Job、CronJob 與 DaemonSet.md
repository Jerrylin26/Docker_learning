# 第二階段｜第 8 題：Job、CronJob 與 DaemonSet

> **第一次得分：** 92 / 100???**第二次得分：** ???**學習狀態：** 已通過

<details>
<summary>章節導覽</summary>

- [一、為什麼需要 Job、CronJob 與 DaemonSet？](#s1)
- [二、Job：完成任務就結束](#s2)
- [三、completions 與 parallelism](#s3)
- [四、restartPolicy 與 backoffLimit](#s4)
- [情境 A：Workload 選擇與觀念（20 分）](#s5)
- [情境 B：Job YAML 與行為判斷（25 分）](#s6)
- [五、CronJob：定期建立 Job](#s7)
- [六、Cron 排程語法](#s8)
- [七、CronJob YAML 與重要欄位](#s9)
- [八、concurrencyPolicy 與 suspend](#s10)
- [情境 C：CronJob YAML 與排程（25 分）](#s11)
- [九、DaemonSet：每台符合條件的 Node 一個 Pod](#s12)
- [十、nodeSelector 與 Node Label](#s13)
- [情境 D：DaemonSet YAML 與行為判斷（20 分）](#s14)
- [十一、DaemonSet 自動修復觀念](#s15)
- [情境 E：故障排查與 kubectl（10 分）](#s16)
- [額外問題 1：readOnly 什麼時候應該設定？](#s17)
- [額外問題 2：保留 5 個成功 Job 等於保留 5 份備份嗎？](#s18)
- [額外問題 3：修改 CronJob Image，舊 Job 會更新嗎？](#s19)
- [額外問題 4：手動從 CronJob 建立 Job](#s20)
- [額外問題 5：如何查看 Job 所有 Pod 的 Logs？](#s21)
- [額外問題 6：kubectl 資源名稱忘記怎麼辦？](#s22)
- [十二、本題曾經犯過的錯誤](#s23)
- [十三、完整 kubectl 指令整理](#s24)
- [十四、未來 Cluster 實際驗證流程](#s25)
- [十五、五種 Workload 完整比較](#s26)
- [十六、RAG 系統 Workload 整合規劃](#s27)
- [十七、本題核心觀念總整理](#s28)
- [十八、最簡單的生活化記憶表](#s29)
- [十九、最終評分](#s30)
- [二十、課程進度](#s31)

</details>

<a id="s1"></a>

## 一、為什麼需要 Job、CronJob 與 DaemonSet？

之前學過的 Deployment 與 StatefulSet， 主要是讓應用程式持續運作。

**但是 RAG 系統還有其他需求：**

- 一次性處理 10,000 份 PDF。
- 每天凌晨備份 PostgreSQL。
- 每隔 30 分鐘更新 RAG 文件。
- 每台 GPU Server 執行監控程式。
- 每台 Worker Node 收集系統 Log。
- 系統上線前執行 Database Migration。

這些需求不一定適合使用 Deployment。

### 小學生版理解

**Deployment：**

一直營業的商店。

即使某個店員離開， 也會補充新店員，維持商店營業。

**StatefulSet：**

每個學生都有固定學號及專屬置物櫃。

即使學生換教室， 仍然維持原本的身分及儲存關係。

**Job：**

老師交代一份作業。

作業完成後就可以休息， 不需要一直重複完成相同作業。

**CronJob：**

老師每天固定時間交代一份作業。

例如每天凌晨 3 點進行資料庫備份。

**DaemonSet：**

每間符合條件的教室， 都必須安排一位管理員。

如果新增教室， 就新增一位管理員。

如果管理員離開， 就重新安排一位管理員。

### Workload 基本比較

| 元件 | 主要目的 | RAG 使用情境 |
|-------------|----------------------|--------------------|
| Deployment | 持續執行應用程式 | FastAPI、Frontend |
| StatefulSet | 穩定身分與儲存對應 | PostgreSQL |
| Job | 完成一次性任務 | 批次 PDF 處理 |
| CronJob | 定時建立任務 | 每日備份 |
| DaemonSet | 每個符合條件的 Node | GPU 監控、Log 收集 |

<a id="s2"></a>

## 二、Job：完成任務就結束

**Job 的主要目標：**

確保指定數量的任務成功完成。

而不是讓 Container 一直保持 Running。

**假設 Python 程式：**

```python
# process_documents.py
def main():
    print("開始處理 PDF")
    print("進行文字切割")
    print("產生 Embedding")
    print("寫入 Vector DB")
if __name__ == "__main__":
    main()
```

執行完成後，Python 程式就會結束。

### Deployment 與 Job 的差異

**Deployment：**

```text
啟動 Container
↓ Python 程式執行
↓ Python 程式成功結束
↓ Kubelet 重新啟動 Container
↓ Python 程式再次執行
```

**因為 Deployment 的 Pod 使用：**

```yaml
restartPolicy: Always
```

**Job：**

```text
啟動 Container
↓ Python 程式執行
↓ Python 程式成功結束
↓ Pod 成功完成
↓ Job 達到指定成功完成次數
↓ Job Complete
```

Job 完成後不會為了維持 Running 狀態， 一直重新執行已完成的任務。

### Job YAML 基本範例

```yaml
apiVersion: batch/v1
kind: Job
metadata:
  name: demo-job
  namespace: rag
spec:
  completions: 1
  parallelism: 1
  backoffLimit: 3
  template:
    spec:
      restartPolicy: Never
      containers:
        - name: worker
          image: busybox:1.36
          command: ["echo", "Task completed"]
```

**注意：**

**Job 使用：**

```yaml
apiVersion: batch/v1
```

**Deployment、StatefulSet 與 DaemonSet 使用：**

```yaml
apiVersion: apps/v1
```

### Job 重要欄位

| 欄位 | 用途 |
|---------------|------------------------|
| completions | 需要成功完成幾次 |
| parallelism | 預期同時執行幾個 Pod |
| backoffLimit | 失敗重試限制 |
| restartPolicy | Container 重啟策略 |
| template | Pod 的建立模板 |

Job 沒有 replicas。

因為 Job 的目標不是維持固定 Pod 數量。

而是讓任務達到指定成功完成次數。

Job 通常也不需要自行撰寫 selector。

Kubernetes 會自動建立及管理 Job 所需的 Selector 與 Pod Label。

<a id="s3"></a>

## 三、completions 與 parallelism

### 1. completions

```yaml
completions: 8
```

代表 Job 需要累積 8 次成功的 Pod 完成結果。

**不是代表：**

一定只會建立 8 個 Pod。

如果有 Pod 執行失敗， Job 可能需要建立額外的 Pod 進行重試。

### 2. parallelism

```yaml
parallelism: 2
```

代表 Job 預期同時執行 2 個 Pod。

實際同時執行的 Pod 數量， 可能因 Cluster 資源、排程條件、 Pod 終止狀態及其他因素而不同。

### 3. 兩者整合

```yaml
spec:
  completions: 8
  parallelism: 2
```

**簡化示意：**

**第一批：**

Pod 1 Pod 2

**第二批：**

Pod 3 Pod 4

**第三批：**

Pod 5 Pod 6

**第四批：**

Pod 7 Pod 8

**總共需要：**

8 次成功完成。

但是實際上不需要等待整批完成， 才能開始下一批。

**例如：**

**時間 1：**

Pod 1：Running Pod 2：Running

**時間 2：**

Pod 1：Succeeded Pod 2：Running

**時間 3：**

Pod 2：Running Pod 3：Running

只要有可用的並行名額， Job Controller 就可以安排新的 Pod。

### 4. Kubernetes 會自動分配 PDF 嗎？

假設有 1,000 份 PDF。

**Job：**

```yaml
completions: 10
parallelism: 5
```

Kubernetes 不會自動將 1,000 份 PDF 平均分成 10 組。

**它不知道：**

- 哪些 PDF 已經處理。
- 哪些 PDF 尚未處理。
- 哪個 Pod 應該處理哪些 PDF。
- 是否有兩個 Pod 正在處理相同 PDF。

需要應用程式另外設計任務分配方式。

**常見方式：**

- 工作佇列（Task Queue）。
- PostgreSQL 任務資料表。
- Redis Queue。
- Indexed Job。
- 應用程式自行進行資料分割。

**例如：**

```text
PDF Task Queue
    ├── Worker Pod 1 領取任務
    ├── Worker Pod 2 領取任務
    └── Worker Pod 3 領取任務
```

Kubernetes 負責執行 Pod。

應用程式負責分配及完成業務任務。

**注意：**

即使使用 Job， 也應考慮失敗重試可能造成任務重複執行。

例如將同一份 PDF 重複寫入 Vector DB。

應用程式可以透過唯一識別碼、 任務狀態或冪等性設計避免重複資料。

<a id="s4"></a>

## 四、restartPolicy 與 backoffLimit

### 1. restartPolicy

restartPolicy 用來決定 Container 結束後， Kubelet 是否在原本 Pod 內重新啟動 Container。

| 設定 | 成功結束後 | 失敗結束後 |
|-----------|------------|------------|
| Always | 重新啟動 | 重新啟動 |
| OnFailure | 不重新啟動 | 重新啟動 |
| Never | 不重新啟動 | 不重新啟動 |

**Job 只允許：**

```yaml
restartPolicy: Never
```

**或者：**

```yaml
restartPolicy: OnFailure
```

**Job 不允許：**

```yaml
restartPolicy: Always
```

因為 Job 需要讓任務成功結束， 而不是讓 Container 永遠持續執行。

**注意大小寫：**

**正確：**

Never OnFailure Always

**錯誤：**

never onfailure always

### 2. Exit Code

程式結束時，可以回傳 Exit Code。

**通常：**

**Exit Code 0：**

代表程式成功完成。

**非零 Exit Code：**

通常代表程式執行失敗。

**例如：**

**Python：**

```python
import sys
sys.exit(0)
```

代表成功。

**Python：**

```python
import sys
sys.exit(1)
```

代表失敗。

Kubernetes 並不知道 Python 的業務邏輯 是否真的正確完成。

因此應用程式需要正確回傳執行結果。

**例如：**

備份資料庫失敗， 卻仍然回傳 Exit Code 0。

Kubernetes 可能會認為 Job 已成功完成， 但實際上沒有產生有效的備份。

### 3. backoffLimit

```yaml
backoffLimit: 4
```

代表 Job 的失敗重試限制設定為 4。

**例如：**

Python 程式無法連接 PostgreSQL。

Container 執行失敗。

Job 可以依照 restartPolicy、 backoffLimit 等設定進行重試。

達到失敗限制後， Job 會被標記為 Failed。

**注意：**

backoffLimit 不是固定的 Pod 總數。

實際失敗計算方式與重試行為， 會受到 restartPolicy 等設定影響。

### 4. Never 與 OnFailure 的差異

```yaml
restartPolicy: Never
```

```text
Pod 1
↓ Container 失敗
↓ Pod Failed
↓ Job Controller 判斷是否仍可重試
↓ 可能建立 Pod 2
```

```yaml
restartPolicy: OnFailure
```

```text
Pod 1
↓ Container 失敗
↓ Kubelet 可能在 Pod 1 內重啟 Container
↓ 再次執行任務
```

**重要區別：**

**Kubelet：**

負責原本 Pod 裡面的 Container 重啟。

**Job Controller：**

負責根據 Job 的期望狀態， 判斷是否需要建立其他 Pod。

兩者不是同一種機制。

### 5. Job 完成後，資源會消失嗎？

不一定。

Job 完成後， Job 資源及已完成的 Pod 通常仍然保留。

**可以使用 kubectl 查看：**

- 執行狀態。
- 完成數量。
- 執行時間。
- Logs。

**也可以設定：**

```yaml
ttlSecondsAfterFinished: 3600
```

代表 Job 完成或失敗後， 經過 3600 秒便符合自動清理條件。

<a id="s5"></a>

## 情境 A：Workload 選擇與觀念（20 分）

### A-1. 選擇適當的 Kubernetes 元件

| 使用情境 | 正確答案 |
|---------------------------------------|-------------|
| FastAPI 持續提供 RAG API | Deployment |
| PostgreSQL 固定身分及專屬 PVC | StatefulSet |
| 一次性處理 10,000 份 PDF | Job |
| 每天凌晨備份 PostgreSQL | CronJob |
| 每台 GPU Server 執行 GPU 監控 | DaemonSet |
| 每隔 30 分鐘重新整理 RAG 文件 | CronJob |
| vLLM 持續提供 LLM 推論服務 | Deployment |
| 每台 Worker Node 收集系統 Log | DaemonSet |
| 系統上線前執行一次資料庫 Migration | Job |

### A-2. 觀念問題

**Q1：**

Job 的 Python 程式成功執行完成後， 是否需要一直保持 Container Running？

**答案：**

不需要。

Job 的目標是完成任務， 不是維持 Container 持續執行。

**Q2：**

CronJob 是直接建立 Pod， 還是先建立其他 Kubernetes 資源？

**答案：**

先建立 Job。

**完整關係：**

```text
CronJob
↓ Job
↓ Pod
↓ Container
```

**Q3：**

DaemonSet 為什麼沒有 replicas？

**答案：**

因為 DaemonSet 的期望 Pod 數量， 由符合部署條件的 Node 數量決定。

不是由使用者指定 replicas。

**Q4：**

如果 Job 有十個 Pod， Kubernetes 是否會自動將 1,000 份 PDF 平均分給它們？

**答案：**

不會。

需要應用程式、工作佇列或 Indexed Job 等方式配合處理任務分配。

本情境最終得分：20 / 20

<a id="s6"></a>

## 情境 B：Job YAML 與行為判斷（25 分）

### B-1. 撰寫 Job YAML（15 分）

**需求：**

| 項目 | 需求 |
|------------------|-----------------------------------------|
| Job Name | document-processing |
| Namespace | rag |
| 成功完成次數 | 8 |
| 並行 Pod 數量 | 2 |
| 失敗重試限制 | 4 |
| restartPolicy | Never |
| Container Name | worker |
| Image | rag-worker:v1 |
| Command | ["python", "/app/process_documents.py"] |
| ConfigMap | rag-config |
| Secret | rag-secret |
| 注入方式 | envFrom |
| Volume Name | temp-data |
| Volume Type | emptyDir |
| Mount Path | /app/temp |

假設 Python 程式已經具有正確的文件任務分配機制。

**完整正確 YAML：**

```yaml
apiVersion: batch/v1
kind: Job
metadata:
  name: document-processing
  namespace: rag
spec:
  completions: 8
  parallelism: 2
  backoffLimit: 4
  template:
    spec:
      restartPolicy: Never
      containers:
        - name: worker
          image: rag-worker:v1
          command: ["python", "/app/process_documents.py"]
          envFrom:
            - configMapRef:
                name: rag-config
            - secretRef:
                name: rag-secret
          volumeMounts:
            - name: temp-data
              mountPath: /app/temp
      volumes:
        - name: temp-data
          emptyDir: {}
```

**完整元件關係：**

```text
Job：document-processing
↓ Job Controller
↓ 建立 Worker Pod
↓ Scheduler 選擇 Node
↓ Kubelet 啟動 Container
↓ 讀取 ConfigMap 與 Secret
↓ 掛載 emptyDir 至 /app/temp
↓ 執行 process_documents.py
↓ 成功完成任務
↓ 累積 8 次成功完成
↓ Job Complete
```

**注意：**

本題 emptyDir 需要讓 Worker 寫入暫存檔。

**因此不應設定：**

```yaml
readOnly: true
```

### B-2. Job 行為判斷（10 分）

假設 Job 正常執行， 沒有發生錯誤且 Cluster 資源充足。

**Q1：**

Job 需要多少個 Pod 成功完成才算完成任務？

**答案：**

8 個。

**因為：**

```yaml
completions: 8
```

**Q2：**

預期同時執行多少個 Pod？

**答案：**

2 個。

**因為：**

```yaml
parallelism: 2
```

**Q3：**

第一個 Pod 成功完成後， 是否一定要等第二個 Pod 完成， 才能啟動下一個 Pod？

**答案：**

不需要。

只要有可用的並行名額， Job Controller 就可以安排新的 Pod。

**Q4：**

Job 全部完成後， Kubernetes 是否會像 Deployment 一樣 一直建立新的 Pod？

**答案：**

不會。

因為 Job 已經達到指定的成功完成次數。

**Q5：**

使用 emptyDir 儲存的暫存檔， 會不會自動提供給下一個新建立的 Job Pod？

**答案：**

不會。

emptyDir 是 Pod 專屬的暫存空間。

不同 Pod 的 emptyDir 是獨立的。

**例如：**

**Worker Pod 1：**

/app/temp/document.pdf

**Worker Pod 2：**

/app/temp/

不會因為路徑相同， 就自動取得 Pod 1 的檔案。

本情境最終得分：25 / 25

<a id="s7"></a>

## 五、CronJob：定期建立 Job

**CronJob 的主要目的：**

在指定時間自動建立 Job。

**例如：**

每天凌晨 3 點備份 PostgreSQL。

**如果使用普通 Job：**

每天都需要手動建立新的 Job。

**如果使用 CronJob：**

Kubernetes 會依照排程， 自動建立對應的 Job。

**完整關係：**

```text
CronJob Controller
↓ 根據 schedule 建立 Job
↓ Job Controller
↓ 建立 Pod
↓ Scheduler
↓ 選擇 Node
↓ Kubelet
↓ 啟動 Container
↓ 執行備份程式
```

**注意：**

CronJob 不直接執行 Python。

CronJob 負責建立 Job。

Job 負責管理任務 Pod。

Container 實際執行 Python 程式。

<a id="s8"></a>

## 六、Cron 排程語法

Cron Schedule 有五個欄位。

```text
* * * * * │ │ │ │ │
│ │ │ │ └── 星期幾（0～6，0 為星期日）
│ │ │ └──── 月份（1～12）
│ │ └────── 日期（1～31）
│ └──────── 小時（0～23）
└────────── 分鐘（0～59）
```

**記憶順序：**

分鐘、小時、日期、月份、星期

### 常見特殊符號

***：**

代表所有可能的值。

***/N：**

代表每隔 N 個欄位單位。

**-：**

代表範圍。

**,：**

代表指定多個值。

**例如：**

*/30

代表每隔 30 分鐘。

1-5

代表星期一到星期五， 如果使用於星期欄位。

1,3,5

代表星期一、星期三、星期五， 如果使用於星期欄位。

### 常見排程範例

| schedule | 執行時間 |
|------------------|---------------------------|
| "* * * * *" | 每分鐘 |
| "*/5 * * * *" | 每 5 分鐘 |
| "*/15 * * * *" | 每 15 分鐘 |
| "*/30 * * * *" | 每 30 分鐘 |
| "0 * * * *" | 每小時整點 |
| "0 2 * * *" | 每天凌晨 2 點 |
| "0 3 * * *" | 每天凌晨 3 點 |
| "30 8 * * *" | 每天上午 8:30 |
| "30 23 * * *" | 每天晚上 11:30 |
| "0 9 * * 1" | 每星期一上午 9 點 |
| "0 10 * * 5" | 每星期五上午 10 點 |
| "0 6 1 * *" | 每月 1 日上午 6 點 |
| "0 9 * * 1-5" | 星期一至五上午 9 點 |
| "0 9 * * 1,3,5" | 星期一、三、五上午 9 點 |

### 每 30 分鐘執行一次的正確理解

```yaml
schedule: "*/30 * * * *"
```

**例如執行時間：**

08:00 08:30 09:00 09:30 10:00 10:30

**不是代表：**

任務執行完成後， 再等待 30 分鐘。

CronJob 是根據時鐘排程， 不是根據上一次任務完成時間計算下一次排程。

**例如：**

08:00 開始執行。

08:20 完成。

下一次排程仍然是 08:30。

而不是 08:50。

### timeZone

```yaml
schedule: "0 3 * * *"
timeZone: "Asia/Taipei"
```

代表每天台灣時間凌晨 3 點執行。

如果沒有設定 timeZone， CronJob 會依 kube-controller-manager 的本地時區解讀排程。

timeZone 自 Kubernetes v1.27 起為 Stable。

<a id="s9"></a>

## 七、CronJob YAML 與重要欄位

### 基本 YAML

```yaml
apiVersion: batch/v1
kind: CronJob
metadata:
  name: daily-report
  namespace: rag
spec:
  schedule: "0 8 * * *"
  timeZone: "Asia/Taipei"
  concurrencyPolicy: Forbid
  successfulJobsHistoryLimit: 3
  failedJobsHistoryLimit: 1
  jobTemplate:
    spec:
      backoffLimit: 2
      template:
        spec:
          restartPolicy: Never
          containers:
            - name: reporter
              image: busybox:1.36
              command: ["echo", "Generate report"]
```

### 重要欄位

| 欄位 | 用途 |
|----------------------------|--------------------------|
| schedule | 定期建立 Job 的時間 |
| timeZone | 排程使用的時區 |
| concurrencyPolicy | 前一次 Job 尚未完成時的處理 |
| successfulJobsHistoryLimit | 保留成功 Job 的數量 |
| failedJobsHistoryLimit | 保留失敗 Job 的數量 |
| jobTemplate | Job 的建立模板 |
| suspend | 暫停後續排程 |

### CronJob 的 YAML 層級

**CronJob：**

```yaml
spec:
  schedule:
  timeZone:
  concurrencyPolicy:
  successfulJobsHistoryLimit:
  failedJobsHistoryLimit:
  suspend:
  jobTemplate:
    spec:
      completions:
      parallelism:
      backoffLimit:
      template:
        metadata:
          labels:
        spec:
          restartPolicy:
          nodeSelector:
          containers:
            - name:
              image:
              command:
              env:
              envFrom:
              volumeMounts:
          volumes:
```

**分成三層：**

**第一層：**

CronJob spec

負責排程設定。

**第二層：**

jobTemplate.spec

負責 Job 的任務設定。

**第三層：**

jobTemplate.spec.template.spec

負責 Pod 的設定。

**簡單記憶：**

CronJob 裡面包著 Job。

Job 裡面包著 Pod。

Pod 裡面包著 Container。

<a id="s10"></a>

## 八、concurrencyPolicy 與 suspend

### 1. concurrencyPolicy

假設備份每小時執行一次。

```yaml
schedule: "0 * * * *"
```

**第一個 Job：**

08:00 開始。

預計 09:20 才完成。

09:00 時下一個排程到了。

應該如何處理？

**有三種策略：**

**Allow：**

允許新舊 Job 同時執行。

也是預設策略。

**Forbid：**

如果前一次 Job 仍在執行， 不啟動本次排程的 Job。

**Replace：**

用新排程建立的 Job， 取代仍在執行的舊 Job。

### 三種策略比較

| 策略 | 舊 Job 仍在執行時 |
|---------|---------------------------------|
| Allow | 允許新的 Job 同時執行 |
| Forbid | 本次排程不啟動新的 Job |
| Replace | 停止舊 Job，建立新的 Job |

**假設 PostgreSQL 備份不希望重複執行：**

```yaml
concurrencyPolicy: Forbid
```

**注意：**

Forbid 不代表每次錯過的排程都一定永久消失。

實際是否補執行， 也會受到排程時間與 startingDeadlineSeconds 等條件影響。

### 2. concurrencyPolicy 不是全域鎖

```yaml
concurrencyPolicy: Forbid
```

只限制同一個 CronJob 所管理的 Jobs。

**假設：**

CronJob A：postgres-backup CronJob B：manual-cleanup

兩者仍然可能同時執行。

手動建立的獨立 Job， 也不能假設會受到原本 CronJob 的 Forbid 保護。

**如果應用程式需要更嚴格的互斥控制， 可以另外設計：**

- 資料庫鎖。
- 分散式鎖。
- 任務狀態控制。
- 應用程式層級的互斥機制。

### 3. suspend

```yaml
suspend: true
```

代表暫停後續 CronJob 排程。

**不代表：**

- 刪除 CronJob。
- 刪除已經建立的 Job。
- 停止正在執行的 Job。
- 刪除備份 PVC。

```yaml
suspend: false
```

代表恢復排程。

**注意：**

從 true 改回 false 時， 在某些條件下可能補執行之前錯過的排程。

因此正式環境需要確認排程恢復的影響。

### 4. CronJob 不保證 Exactly Once

CronJob 是定時任務控制機制。

在特殊情況下， 可能發生重複建立或錯過排程。

**因此正式環境應讓應用程式考慮：**

- 任務重複執行。
- 備份檔案重複命名。
- 文件重複寫入。
- 任務失敗重試。
- 冪等性（Idempotency）。

例如同一份文件被處理兩次， 不應無條件產生兩份完全相同的 Vector DB 資料。

<a id="s11"></a>

## 情境 C：CronJob YAML 與排程（25 分）

### C-1. Cron 排程語法（5 分）

| 需求 | 正確 schedule |
|------------------------|----------------|
| 每 30 分鐘執行一次 | */30 * * * * |
| 每天凌晨 3 點 | 0 3 * * * |
| 每天晚上 11:30 | 30 23 * * * |
| 每星期五上午 10 點 | 0 10 * * 5 |
| 每月 1 日上午 6 點 | 0 6 1 * * |

實際 YAML 建議使用引號。

**例如：**

```yaml
schedule: "*/30 * * * *"
```

### C-2. PostgreSQL Backup CronJob（15 分）

**需求：**

| 項目 | 需求 |
|----------------------------|-------------------------------|
| CronJob Name | postgres-backup |
| Namespace | rag |
| 執行時間 | 每天凌晨 3 點 |
| Time Zone | Asia/Taipei |
| concurrencyPolicy | Forbid |
| successfulJobsHistoryLimit | 5 |
| failedJobsHistoryLimit | 2 |
| backoffLimit | 3 |
| restartPolicy | Never |
| Container Name | backup |
| Image | rag-backup:v1 |
| Command | ["python", "/app/backup.py"] |
| ConfigMap | rag-config |
| Secret | rag-secret |
| 注入方式 | envFrom |
| PVC | backup-pvc |
| Volume Name | backup-data |
| Mount Path | /backup |

**假設：**

- backup-pvc 已經建立且可用。
- backup.py 已經具有資料庫備份功能。
- 備份程式會將備份檔案寫入 /backup。
- Image 已經準備好。
- PostgreSQL 可以正常連線。

**完整正確 YAML：**

```yaml
apiVersion: batch/v1
kind: CronJob
metadata:
  name: postgres-backup
  namespace: rag
spec:
  schedule: "0 3 * * *"
  timeZone: "Asia/Taipei"
  concurrencyPolicy: Forbid
  successfulJobsHistoryLimit: 5
  failedJobsHistoryLimit: 2
  jobTemplate:
    spec:
      backoffLimit: 3
      template:
        spec:
          restartPolicy: Never
          containers:
            - name: backup
              image: rag-backup:v1
              command: ["python", "/app/backup.py"]
              envFrom:
                - configMapRef:
                    name: rag-config
                - secretRef:
                    name: rag-secret
              volumeMounts:
                - name: backup-data
                  mountPath: /backup
          volumes:
            - name: backup-data
              persistentVolumeClaim:
                claimName: backup-pvc
```

### 完整運作流程

```text
CronJob：postgres-backup
↓ 每天台灣時間凌晨 03:00
↓ CronJob Controller 建立 Job
↓ Job Controller 建立 Backup Pod
↓ Kubelet 啟動 Backup Container
↓ 讀取 rag-config 讀取 rag-secret
↓ 掛載 backup-pvc 至 /backup
↓ 執行 python /app/backup.py
↓ 連接 PostgreSQL Service
↓ 讀取資料庫內容
↓ 備份檔案寫入 /backup
↓ PVC / PV / Storage
↓ Python 程式成功結束
↓ Job Complete
```

備份 Pod 被刪除後， 備份檔案仍然可以保留。

**前提：**

- PVC 保留。
- 底層儲存正常。
- 備份檔案已經正確寫入。

**注意：**

正式環境的 PostgreSQL 備份， 仍需要考慮獨立備份儲存、 備份保留策略及復原驗證。

### C-3. CronJob 行為判斷（5 分）

**Q1：**

如果昨天的備份還沒執行完成， 今天凌晨 3 點到了，

```yaml
concurrencyPolicy: Forbid
```

會如何處理？

**答案：**

本次排程不啟動新的 Job， 避免同一個 CronJob 的備份任務重疊。

**Q2：**

如果修改 CronJob 的 Image， 已經開始執行的舊 Job 會立即更換 Image 嗎？

**答案：**

不會。

修改 CronJob 的 Job Template， 只會影響之後新建立的 Job。

已經建立的 Job 不會自動改變原本的 Image。

**Q3：**

如果備份檔案使用 emptyDir 而不是 PVC， 當備份 Pod 被刪除時， 備份檔案會怎樣？

**答案：**

備份檔案會隨 emptyDir 被刪除。

因此不適合用 emptyDir 作為 需要長期保留的備份儲存。

**Q4：**

如果希望暫停未來的排程， 應該將 suspend 設定成什麼值？

**答案：**

```yaml
suspend: true
```

**Q5：**

暫停 CronJob 後， 已經執行中的 Job 會自動停止嗎？

**答案：**

不會。

suspend 只影響後續 CronJob 排程， 不會自動停止已經執行中的 Job。

本情境最終得分：25 / 25

<a id="s12"></a>

## 九、DaemonSet：每台符合條件的 Node 一個 Pod

**DaemonSet 的主要目的：**

在每台符合部署條件的 Node 上， 維持一份對應的 Pod。

**例如：**

```text
GPU Server 1
↓ GPU Monitor Pod 1
```

```text
GPU Server 2
↓ GPU Monitor Pod 2
```

```text
GPU Server 3
↓ GPU Monitor Pod 3
```

**新增 GPU Server 4 後：**

```text
GPU Server 4
↓ 自動建立 GPU Monitor Pod 4
```

DaemonSet 不需要修改 replicas。

### DaemonSet 適合的情境

- GPU 使用率監控。
- GPU Memory 使用率監控。
- GPU 溫度監控。
- Node CPU 監控。
- Node Memory 監控。
- Node 磁碟監控。
- Node Log 收集。
- 部分 Kubernetes 網路元件。
- 部分儲存驅動的 Node 元件。

實際監控 GPU 仍需要相應的監控軟體、 GPU Driver 與裝置存取設定。

單純建立 DaemonSet 並不會自動取得 GPU 指標。

### DaemonSet 基本 YAML

```yaml
apiVersion: apps/v1
kind: DaemonSet
metadata:
  name: node-monitor
  namespace: rag
spec:
  selector:
    matchLabels:
      app: node-monitor
  template:
    metadata:
      labels:
        app: node-monitor
    spec:
      containers:
        - name: monitor
          image: busybox:1.36
          command: ["sleep", "3600"]
```

以上只是模擬 Node 上存在一個 Monitor Pod。

BusyBox 並沒有真正執行 GPU 監控。

DaemonSet 的 YAML 與 Deployment 很相似。

**主要差異：**

DaemonSet 沒有 replicas 欄位。

### Deployment replicas 與 DaemonSet 差異

假設有三台 Node。

**Deployment：**

```yaml
replicas: 3
```

**可能的結果：**

Node 1： Pod 1 Pod 2

Node 2： Pod 3

Node 3： 沒有 Pod

**也可能剛好平均分配：**

Node 1： Pod 1

Node 2： Pod 2

Node 3： Pod 3

但是單靠 replicas: 3， 不能保證每台 Node 都有一個 Pod。

**DaemonSet：**

Node 1： Monitor Pod 1

Node 2： Monitor Pod 2

Node 3： Monitor Pod 3

假設三台 Node 都符合部署條件， DaemonSet 會嘗試維持這個期望狀態。

### DaemonSet 新增 Node 的行為

**原本：**

符合條件的 Node：3

期望 Pod 數量：3

**新增一台符合條件的 Node：**

符合條件的 Node：4

期望 Pod 數量：4

不需要手動修改 DaemonSet YAML， 也不需要執行 scale。

DaemonSet Controller 會自動處理。

<a id="s13"></a>

## 十、nodeSelector 與 Node Label

假設 Cluster 有五台 Node。

| Node | Label |
|--------------|-----------|
| gpu-worker-1 | gpu=true |
| gpu-worker-2 | gpu=true |
| gpu-worker-3 | gpu=true |
| cpu-worker-1 | gpu=false |
| cpu-worker-2 | gpu=false |

**如果只希望部署到 GPU Node：**

```yaml
spec:
  template:
    spec:
      nodeSelector:
        gpu: "true"
```

**結果：**

gpu-worker-1： 建立 Pod

gpu-worker-2： 建立 Pod

gpu-worker-3： 建立 Pod

cpu-worker-1： 不建立 Pod

cpu-worker-2： 不建立 Pod

**因此 DaemonSet 的期望 Pod 數量為：**

3

### selector 與 nodeSelector 的差異

```yaml
selector:
  matchLabels:
    app: gpu-monitor
```

**代表：**

DaemonSet 要管理哪些 Pod。

```yaml
template:
  metadata:
    labels:
      app: gpu-monitor
```

**代表：**

新建立的 Pod 具有什麼 Label。

```yaml
nodeSelector:
  gpu: "true"
```

**代表：**

Pod 可以部署在哪些符合 Label 的 Node。

**比較：**

| 欄位 | 選擇對象 |
|-------------------------------|----------|
| spec.selector.matchLabels | Pod |
| spec.template.metadata.labels | Pod Label |
| spec.template.spec.nodeSelector| Node |

**注意：**

nodeSelector 不是 DaemonSet 專屬功能。

**以下 Workload 的 Pod Template 都可以使用：**

- Deployment。
- StatefulSet。
- Job。
- CronJob。
- DaemonSet。

**實際是否能成功排程， 還受到以下條件影響：**

- Node Label。
- Node 資源。
- Taints。
- Tolerations。
- Node Affinity。
- 其他排程限制。

**另外：**

```yaml
gpu: "true"
```

只是本題假設管理者建立的 Node Label。

不代表 Kubernetes 看到這個 Label， 就會自動安裝 GPU Driver 或配置 GPU 資源。

真正的 GPU 資源分配， 會在後續 GPU 與資源調度階段學習。

<a id="s14"></a>

## 情境 D：DaemonSet YAML 與行為判斷（20 分）

### D-1. GPU Monitor DaemonSet（15 分）

**需求：**

| 項目 | 需求 |
|-----------------------|----------------------|
| DaemonSet Name | gpu-monitor |
| Namespace | rag |
| Selector | app: gpu-monitor |
| Pod Label | app: gpu-monitor |
| Node Selector | gpu: "true" |
| Container Name | monitor |
| Image | rag-gpu-monitor:v1 |
| Volume Name | node-logs |
| Volume Type | hostPath |
| Node Path | /var/log |
| Container Mount Path | /host/logs |
| readOnly | true |

假設監控 Image 已經設定好啟動指令。

**完整正確 YAML：**

```yaml
apiVersion: apps/v1
kind: DaemonSet
metadata:
  name: gpu-monitor
  namespace: rag
spec:
  selector:
    matchLabels:
      app: gpu-monitor
  template:
    metadata:
      labels:
        app: gpu-monitor
    spec:
      nodeSelector:
        gpu: "true"
      containers:
        - name: monitor
          image: rag-gpu-monitor:v1
          volumeMounts:
            - name: node-logs
              mountPath: /host/logs
              readOnly: true
      volumes:
        - name: node-logs
          hostPath:
            path: /var/log
```

**完整資源關係：**

```text
DaemonSet：gpu-monitor
↓ DaemonSet Controller
↓ 找出符合條件的 Node
↓ gpu: "true"
↓ 為每台符合條件的 Node 建立 Pod
↓ Scheduler 排程至對應 Node
↓ Kubelet 啟動 Monitor Container
↓ 掛載 Node 的 /var/log
↓ Container 透過 /host/logs 讀取資料
```

### hostPath 實際對應

**Node：**

/var/log

**Container：**

/host/logs

**Volume：**

node-logs

**假設有三台 GPU Node：**

```text
GPU Node 1： Monitor Pod 1
↓ 讀取 GPU Node 1 的 /var/log
```

```text
GPU Node 2： Monitor Pod 2
↓ 讀取 GPU Node 2 的 /var/log
```

```text
GPU Node 3： Monitor Pod 3
↓ 讀取 GPU Node 3 的 /var/log
```

每個 Monitor Pod 讀取的是所在 Node 的檔案。

不是所有 Monitor Pod 都共用同一份 /var/log。

### 為什麼要設定 readOnly: true？

監控程式只需要讀取 Node 的 Log。

不應隨意修改 Node 的系統檔案。

```yaml
volumeMounts:
  - name: node-logs
    mountPath: /host/logs
    readOnly: true
```

這樣可以限制該掛載路徑的寫入操作。

**注意：**

hostPath 本身涉及 Node 檔案存取， 仍然需要安全權限管理。

readOnly 不代表敏感資料不會被讀取。

### D-2. DaemonSet 行為判斷（5 分）

假設所有 Node 正常且資源充足。

**Q1：**

目前 DaemonSet 預期會建立幾個 Monitor Pod？

**答案：**

3 個。

**因為有三台 Node 符合：**

```yaml
gpu: "true"
```

**Q2：**

新增一台具有 gpu=true Label 的 Worker Node， 會自動建立 Monitor Pod 嗎？

**答案：**

會。

DaemonSet Controller 會嘗試在新增的 符合條件的 Node 上建立 Pod。

**Q3：**

新增一台具有 gpu=false Label 的 Worker Node， 會建立 Monitor Pod 嗎？

**答案：**

不會。

因為不符合 nodeSelector。

**Q4：**

如果手動刪除某個符合條件的 Node 上的 Monitor Pod，DaemonSet 會重新建立嗎？

**答案：**

會。

**因為 DaemonSet 的期望狀態是：**

每台符合條件的 Node 都有一個 Monitor Pod。

**Q5：**

為什麼不能單純使用 Deployment replicas: 3， 就保證每台 GPU Server 都有一個 Monitor Pod？

**答案：**

Deployment 只負責維持指定的 Pod 副本數量。

Pod 由 Scheduler 根據排程規則安排。

單靠 replicas: 3， 不能保證三個 Pod 剛好分布在三台 GPU Node。

本情境最終得分：20 / 20

<a id="s15"></a>

## 十一、DaemonSet 自動修復觀念

DaemonSet 雖然沒有 replicas， 但仍然具有 Controller。

**假設原本：**

Node 1： Monitor Pod 1

Node 2： Monitor Pod 2

Node 3： Monitor Pod 3

**手動刪除 Monitor Pod 1：**

Node 1： 沒有 Monitor Pod

Node 2： Monitor Pod 2

Node 3： Monitor Pod 3

**DaemonSet Controller 偵測：**

Node 1 仍然符合部署條件。

但是缺少 Monitor Pod。

**因此：**

```text
DaemonSet Controller
↓ 建立新的 Pod
↓ 排程至 Node 1
↓ Kubelet 啟動新的 Monitor Container
```

**最終恢復：**

Node 1： Monitor Pod 4

Node 2： Monitor Pod 2

Node 3： Monitor Pod 3

新 Pod 的名稱及 UID 通常會不同。

**重要觀念：**

沒有 replicas 欄位， 不代表沒有自動修復能力。

### 延伸練習

原本有三台符合條件的 GPU Node。

**依序執行以下操作：**

**操作一：**

手動刪除 Node 1 的 Monitor Pod。

等待 DaemonSet Controller 修復。

**結果：**

3 個 Pod。

**操作二：**

新增一台符合條件的 GPU Node。

**結果：**

4 個 Pod。

**操作三：**

**將 Node 2 的 Label 從：**

gpu=true

**修改為：**

gpu=false

**結果：**

3 個 Pod。

因為 Node 2 不再符合 DaemonSet 的部署條件， 對應的 Monitor Pod 會被移除。

以上假設 Cluster 正常， 且各操作的 Controller 調整已完成。

### 各種 Controller 自動修復比較

| 元件 | 手動刪除 Pod 後的行為 |
|------------|--------------------------------------|
| 獨立 Pod | 不會自動建立新 Pod |
| Deployment | 透過 ReplicaSet 維持指定副本數 |
| StatefulSet| 重新建立相同序號的 Pod |
| DaemonSet | 在符合條件的 Node 重新建立 Pod |
| Job | 任務未完成且符合重試條件時建立替代 Pod |
| CronJob | 由其建立的 Job 負責管理 Pod |

**Deployment：**

維持 Pod 副本數。

**StatefulSet：**

維持固定 Pod 身分及儲存關係。

**DaemonSet：**

維持每台符合條件的 Node 有自己的 Pod。

**Job：**

維持任務的完成進度。

**CronJob：**

維持定期建立 Job 的排程。

<a id="s16"></a>

## 情境 E：故障排查與 kubectl（10 分）

### E-1. 故障分析（4 分）

**假設以下 Job YAML：**

```yaml
apiVersion: batch/v1
kind: Job
metadata:
  name: test-job
  namespace: rag
spec:
  template:
    spec:
      restartPolicy: Always
      containers:
        - name: worker
          image: busybox:1.36
          command: ["echo", "Hello"]
```

**Q1：**

這份 YAML 有哪個設定錯誤？

**答案：**

```yaml
restartPolicy: Always
```

Job 不允許使用 Always。

**Q2：**

為什麼 Job 不適合使用這個設定？

**答案：**

Job 的目標是讓任務成功完成後結束。

Always 會在 Container 結束後重新啟動。

不符合 Job 的任務完成機制。

**Q3：**

應該修改成哪些合法值？

**答案：**

```yaml
restartPolicy: Never
```

**或者：**

```yaml
restartPolicy: OnFailure
```

注意大小寫。

**Q4：**

如果 Job 的 Container 一直執行 sleep 而不結束， Job 會成功完成嗎？

**答案：**

不會。

因為 Container 尚未成功結束。

Job Controller 尚未取得成功完成的結果。

**如果 Job 有指定：**

activeDeadlineSeconds

也可能在超過允許執行時間後被標記為失敗。

但不會因為一直 Running， 就自動被認定為成功完成。

### E-2. kubectl 操作（6 分）

1. 查看 rag Namespace 的所有 Job。

```bash
kubectl get jobs -n rag
```

2. 查看 rag Namespace 的所有 CronJob。

```bash
kubectl get cronjobs -n rag
```

**簡寫：**

```bash
kubectl get cj -n rag
```

3. 查看 rag Namespace 的所有 DaemonSet。

```bash
kubectl get daemonsets -n rag
```

**簡寫：**

```bash
kubectl get ds -n rag
```

4. 查看 document-processing Job 的詳細資訊。

```bash
kubectl describe job document-processing -n rag
```

5. 查看 document-processing Job 的 Logs。

```bash
kubectl logs job/document-processing -n rag
```

6. 不等待 CronJob 的排程時間， 立即從 postgres-backup CronJob 建立 一個名為 manual-backup 的 Job。

```bash
kubectl create job manual-backup --from=cronjob/postgres-backup -n rag
```

本情境最終得分：10 / 10

<a id="s17"></a>

## 額外問題 1：readOnly 什麼時候應該設定？

**原本的錯誤：**

```yaml
volumeMounts:
  - name: temp-data
    mountPath: /app/temp
    readOnly: true
```

這個 Volume 是用於 Worker 暫存 PDF。

**Worker 需要將檔案寫入：**

/app/temp

但 readOnly: true 代表該掛載路徑不能寫入。

**可能造成 Python 程式出現：**

Read-only file system

### 正確方式一

```yaml
volumeMounts:
  - name: temp-data
    mountPath: /app/temp
    readOnly: false
```

### 正確方式二

```yaml
volumeMounts:
  - name: temp-data
    mountPath: /app/temp
```

readOnly 預設為 false。

因此可以直接省略。

**注意：**

readOnly: false 並不保證一定可以寫入。

實際仍需要檔案系統及 Container 執行帳號 具有適當的寫入權限。

### 常見 Volume 掛載權限

| 使用情境 | 建議掛載方式 |
|----------------------|--------------|
| ConfigMap 設定檔 | 唯讀 |
| Secret 密碼檔案 | 唯讀 |
| Node 系統 Log | 唯讀 |
| PDF 暫存檔案 | 可讀寫 |
| PostgreSQL 資料目錄 | 可讀寫 |
| Vector DB 資料目錄 | 可讀寫 |
| 備份檔案輸出目錄 | 可讀寫 |
| 使用者上傳文件目錄 | 可讀寫 |
| 只需讀取的模型檔案 | 可考慮唯讀 |

ConfigMap 與 Secret Volume 本身就是唯讀資料來源。

設定 readOnly: true 可以讓 YAML 的用途更加明確。

**核心判斷：**

應用程式需要修改這些檔案嗎？

**需要：**

可讀寫。

**不需要：**

可以考慮唯讀。

<a id="s18"></a>

## 額外問題 2：保留 5 個成功 Job 等於保留 5 份備份嗎？

**假設 CronJob 設定：**

```yaml
successfulJobsHistoryLimit: 5
failedJobsHistoryLimit: 2
```

**是否代表 /backup 裡面只保留：**

5 份成功備份 2 份失敗備份

**答案：**

不是。

這兩個欄位管理的是 Kubernetes Job 資源數量， 不是實際備份檔案數量。

**例如：**

**Kubernetes 保留：**

Backup Job 3 Backup Job 4 Backup Job 5 Backup Job 6 Backup Job 7

共 5 個成功 Job。

**但是 PVC 裡面可能仍然存在：**

/backup/ ├── backup-1.sql ├── backup-2.sql ├── backup-3.sql ├── backup-4.sql ├── backup-5.sql ├── backup-6.sql └── backup-7.sql

共 7 份備份檔案。

**刪除 Backup Job 1 及 Backup Job 2， 並不會自動刪除 PVC 裡面的：**

backup-1.sql backup-2.sql

### 如何管理備份檔案保留數量？

**需要額外設計：**

- backup.py 的備份保留邏輯。
- 專門的 Backup Cleanup Job。
- 專門的 Backup Cleanup CronJob。
- 物件儲存的 Lifecycle Policy。
- 備份管理系統。

**例如：**

每日執行備份。

保留最近七天的每日備份。

保留最近四週的每週備份。

保留指定月份的長期備份。

這些屬於備份保留政策， 不是 Kubernetes Job History。

### 相關功能比較

| 功能 | 管理對象 |
|----------------------------|----------------|
| successfulJobsHistoryLimit | 成功 Job 資源 |
| failedJobsHistoryLimit | 失敗 Job 資源 |
| ttlSecondsAfterFinished | 已結束的 Job |
| Backup Retention Policy | 實際備份檔案 |
| PVC / PV | 備份儲存空間 |

持久化儲存與備份檔案管理是不同問題。

正式環境也不能只確認備份 Job 成功， 還需要定期驗證備份是否可以真正復原。

<a id="s19"></a>

## 額外問題 3：修改 CronJob Image，舊 Job 會更新嗎？

**原本 CronJob：**

```yaml
jobTemplate:
  spec:
    template:
      spec:
        containers:
          - name: backup
            image: rag-backup:v1
```

**修改為：**

```yaml
jobTemplate:
  spec:
    template:
      spec:
        containers:
          - name: backup
            image: rag-backup:v2
```

假設舊 Job 已經開始執行。

**結果：**

**舊 Job：**

rag-backup:v1

**之後新建立的 Job：**

rag-backup:v2

CronJob 更新 Template， 不會自動替換已經建立的 Job。

### 與 Deployment 的差異

**Deployment：**

```text
修改 spec.template 的 Image
↓ 觸發新的 Rollout
↓ 依更新策略替換原本的 Pod
```

**CronJob：**

```text
修改 jobTemplate 的 Image
↓ 之後建立的 Job 使用新模板
↓ 既有 Job 不會自動更新
```

**Job：**

建立後，Pod Template 的許多欄位 具有不可變更限制。

不能假設像 Deployment 一樣， 直接修改 Image 就能 Rolling Update。

如果需要使用新版 Image 重新執行任務， 通常需要建立新的 Job， 並評估原本 Job 是否應繼續執行。

<a id="s20"></a>

## 額外問題 4：手動從 CronJob 建立 Job

**假設原本 CronJob：**

postgres-backup

每天凌晨 3 點執行。

現在下午 2 點， 想立即測試備份程式。

不需要修改 CronJob 的 schedule。

**可以執行：**

```bash
kubectl create job manual-backup --from=cronjob/postgres-backup -n rag
```

**完整指令拆解：**

```bash
kubectl create job
```

代表建立一個 Job。

manual-backup

代表新 Job 的名稱。

--from=cronjob/postgres-backup

代表使用 postgres-backup CronJob 的 Job Template。

-n rag

代表資源位於 rag Namespace。

### 運作流程

```text
CronJob：postgres-backup
↓ 取得 jobTemplate
↓ 建立 Job：manual-backup
↓ Job Controller 建立 Backup Pod
↓ 執行 backup.py
↓ 備份資料寫入 PVC
```

這個操作不會修改原本 CronJob 的 schedule。

**原本 CronJob：**

仍然按照每天凌晨 3 點的排程執行。

**新的 manual-backup：**

立即建立任務， 等待 Cluster 排程及啟動 Container。

### 正式環境注意

手動建立的 Job， 不受原 CronJob 的 concurrencyPolicy: Forbid 所提供的排程互斥保護。

**因此可能發生：**

定時 Backup Job 正在執行。

同時手動建立 manual-backup。

兩個備份任務可能同時執行。

所以手動執行前， 應先確認目前是否已有備份任務執行中。

<a id="s21"></a>

## 額外問題 5：如何查看 Job 所有 Pod 的 Logs？

**原本的指令：**

```bash
kubectl logs job/document-processing -n rag
```

這個指令可以查看 Job 所對應 Pod 的 Logs。

但是如果 Job 建立了多個 Pod， 不能假設這個指令會顯示全部 Pod 的 Logs。

**例如：**

document-processing-abc document-processing-def document-processing-ghi

**如果希望查看特定 Pod：**

```bash
kubectl logs document-processing-abc -n rag
```

### 查看 Job 對應的所有 Pod

```bash
kubectl get pods -n rag \
  -l batch.kubernetes.io/job-name=document-processing
```

使用 Kubernetes 為 Job Pod 建立的 Label， 找到對應的 Pod。

### 取得相關 Pod 的 Logs

```bash
kubectl logs -n rag \
  -l batch.kubernetes.io/job-name=document-processing \
  --all-containers=true \
  --prefix=true \
  --tail=-1
```

**參數說明：**

**-l：**

使用 Label Selector 選擇 Pod。

**--all-containers=true：**

顯示所選 Pod 內所有 Container 的 Logs。

**--prefix=true：**

在輸出中標示 Pod 與 Container 來源。

**--tail=-1：**

讀取可取得的全部 Log 行數。

**注意：**

只能取得目前仍可存取的 Container Logs。

如果 Pod 已經被清理、 Log 已經輪替或 Node 已經無法存取， kubectl logs 不一定能取得歷史紀錄。

正式環境應使用集中式 Log 收集系統。

<a id="s22"></a>

## 額外問題 6：kubectl 資源名稱忘記怎麼辦？

不需要硬背所有資源名稱及簡寫。

**可以執行：**

```bash
kubectl api-resources
```

**可以查看：**

- Resource Name。
- Shortnames。
- API Version。
- 是否屬於 Namespace。
- Kind。

**常用資源：**

| 資源 | 完整名稱 | 簡寫 |
|-----------------------|------------------------|--------|
| Pod | pods | po |
| Deployment | deployments | deploy |
| ReplicaSet | replicasets | rs |
| StatefulSet | statefulsets | sts |
| Service | services | svc |
| ConfigMap | configmaps | cm |
| Secret | secrets | 無 |
| PersistentVolume | persistentvolumes | pv |
| PersistentVolumeClaim | persistentvolumeclaims | pvc |
| StorageClass | storageclasses | sc |
| Job | jobs | job* |
| CronJob | cronjobs | cj |
| DaemonSet | daemonsets | ds |
| Namespace | namespaces | ns |

* job 是單數資源名稱，

並非額外的 Shortname。

**例如：**

```bash
kubectl get jobs -n rag
```

**或者：**

```bash
kubectl get job -n rag
```

都可以使用。

<a id="s23"></a>

## 十二、本題曾經犯過的錯誤

### 錯誤 1：將 Worker 暫存空間掛載成唯讀

**錯誤：**

```yaml
volumeMounts:
  - name: temp-data
    mountPath: /app/temp
    readOnly: true
```

**原因：**

Worker 需要寫入 PDF 暫存檔案。

唯讀掛載無法進行寫入。

**正確：**

```yaml
volumeMounts:
  - name: temp-data
    mountPath: /app/temp
```

**或者：**

```yaml
volumeMounts:
  - name: temp-data
    mountPath: /app/temp
    readOnly: false
```

### 錯誤 2：Cron 每 30 分鐘的語法

**錯誤：**

```yaml
schedule: "/30 * * * *"
```

**正確：**

```yaml
schedule: "*/30 * * * *"
```

不能省略第一個 *。

### 錯誤 3：認為 DaemonSet 不會重新建立 Pod

**原本回答：**

手動刪除 Monitor Pod 後， DaemonSet 不會重新建立。

**正確：**

只要 Node 仍然符合條件， DaemonSet Controller 就會嘗試重新建立 Pod。

DaemonSet 沒有 replicas， 不代表沒有自動修復能力。

### 錯誤 4：restartPolicy 大小寫錯誤

**錯誤：**

```yaml
restartPolicy: never
restartPolicy: onfailure
```

**正確：**

```yaml
restartPolicy: Never
restartPolicy: OnFailure
```

Kubernetes 的欄位與列舉值 需要注意大小寫。

### 錯誤 5：CronJob Resource 名稱錯誤

**錯誤：**

```bash
kubectl get crontabs -n rag
```

**正確：**

```bash
kubectl get cronjobs -n rag
```

**或者：**

```bash
kubectl get cj -n rag
```

Crontab 是 Linux 的排程設定概念。

CronJob 是 Kubernetes 的資源名稱。

### 錯誤 6：手動建立 Job 缺少 Namespace

**錯誤：**

```bash
kubectl create job manual-backup --from=cronjob/postgres-backup
```

**正確：**

```bash
kubectl create job manual-backup --from=cronjob/postgres-backup -n rag
```

除非目前 Context 已經設定預設 Namespace 為 rag， 否則需要明確指定 -n rag。

### 補充觀念 1：DaemonSet Pod 數量

**原本回答：**

Pod 數量等於 Node 數量。

**更精確的說法：**

DaemonSet 的期望 Pod 數量， 等於符合部署條件的 Node 數量。

不是 Cluster 所有 Node 的數量。

### 補充觀念 2：Deployment Pod 是否平均分配

**原本回答：**

Scheduler 不會將 Deployment 的 Pod 平均分配到每個 Node。

**更精確的說法：**

Deployment 的 Pod 可能平均分布， 也可能不平均分布。

單靠 replicas 無法保證每台 Node 一個 Pod。

**如果需要控制 Pod 分布， 還可以使用：**

- Pod Anti-Affinity。
- Topology Spread Constraints。

這些內容會在後續資源調度階段學習。

<a id="s24"></a>

## 十三、完整 kubectl 指令整理

```bash
# 查看所有 Job
kubectl get jobs -n rag
```

```bash
# 查看所有 CronJob
kubectl get cronjobs -n rag
```

```bash
# CronJob 簡寫
kubectl get cj -n rag
```

```bash
# 查看所有 DaemonSet
kubectl get daemonsets -n rag
```

```bash
# DaemonSet 簡寫
kubectl get ds -n rag
```

```bash
# 查看 Job 詳細資訊
kubectl describe job document-processing -n rag
```

```bash
# 查看 CronJob 詳細資訊
kubectl describe cronjob postgres-backup -n rag
```

```bash
# 查看 DaemonSet 詳細資訊
kubectl describe daemonset gpu-monitor -n rag
```

```bash
# 查看 Job 完整 YAML
kubectl get job document-processing -n rag -o yaml
```

```bash
# 查看 CronJob 完整 YAML
kubectl get cronjob postgres-backup -n rag -o yaml
```

```bash
# 查看 DaemonSet 完整 YAML
kubectl get daemonset gpu-monitor -n rag -o yaml
```

```bash
# 查看 Job Logs
kubectl logs job/document-processing -n rag
```

```bash
# 查看 Job 對應的所有 Pod
kubectl get pods -n rag \
  -l batch.kubernetes.io/job-name=document-processing
```

```bash
# 查看 Job 相關 Pod 的 Logs
kubectl logs -n rag \
  -l batch.kubernetes.io/job-name=document-processing \
  --all-containers=true \
  --prefix=true \
  --tail=-1
```

```bash
# 手動從 CronJob 建立 Job
kubectl create job manual-backup \
  --from=cronjob/postgres-backup \
  -n rag
```

```bash
# 持續觀察 Job 狀態
kubectl get jobs -n rag -w
```

```bash
# 持續觀察 Pod 狀態
kubectl get pods -n rag -w
```

```bash
# 等待 Job 成功完成
kubectl wait --for=condition=complete \
  job/document-processing \
  -n rag \
  --timeout=600s
```

```bash
# 查看 Pod 與所在 Node
kubectl get pods -n rag -o wide
```

```bash
# 查看所有 GPU Monitor Pod
kubectl get pods -n rag -l app=gpu-monitor -o wide
```

```bash
# 查看 Node Labels
kubectl get nodes --show-labels
```

```bash
# 只查看 GPU Node
kubectl get nodes -l gpu=true
```

```bash
# 為 Node 加上 GPU Label
kubectl label node gpu-worker-1 gpu=true
```

```bash
# 修改 Node Label
kubectl label node gpu-worker-1 gpu=false --overwrite
```

```bash
# 移除 Node Label
kubectl label node gpu-worker-1 gpu-
```

```bash
# 暫停 CronJob
kubectl patch cronjob postgres-backup \
  -n rag \
  --type=merge \
  -p '{"spec":{"suspend":true}}'
```

```bash
# 恢復 CronJob
kubectl patch cronjob postgres-backup \
  -n rag \
  --type=merge \
  -p '{"spec":{"suspend":false}}'
```

```bash
# 查看 DaemonSet 更新狀態
kubectl rollout status daemonset/gpu-monitor -n rag
```

```bash
# 重新部署 DaemonSet Pod
kubectl rollout restart daemonset/gpu-monitor -n rag
```

```bash
# 查看 Kubernetes Resource
kubectl api-resources
```

```bash
# 查看 Namespace Events
kubectl get events -n rag
```

**以下為刪除操作，應先確認影響範圍：**

```bash
# 刪除 Job
kubectl delete job document-processing -n rag
```

```bash
# 刪除手動建立的 Job
kubectl delete job manual-backup -n rag
```

```bash
# 刪除 CronJob
kubectl delete cronjob postgres-backup -n rag
```

```bash
# 刪除 DaemonSet
kubectl delete daemonset gpu-monitor -n rag
```

**注意：**

修改 Node Label 可能影響其他 Workload 的排程。

刪除 Job 可能停止尚未完成的任務。

刪除 DaemonSet 可能停止 Node 監控或 Log 收集。

不要在正式環境未確認影響範圍就直接執行。

<a id="s25"></a>

## 十四、未來 Cluster 實際驗證流程

目前尚未建立實際測試 Cluster。

以下是未來進行實作時可使用的驗證方式。

### 測試一：Job 的成功完成機制

**建立以下 YAML：**

```yaml
apiVersion: batch/v1
kind: Job
metadata:
  name: test-job
  namespace: rag
spec:
  completions: 4
  parallelism: 2
  backoffLimit: 2
  template:
    spec:
      restartPolicy: Never
      containers:
        - name: worker
          image: busybox:1.36
          command:
            - sh
            - -c
            - "echo Start; sleep 10; echo Completed"
```

假設 rag Namespace 已經存在。

**執行：**

```bash
kubectl apply -f test-job.yaml
```

**查看：**

```bash
kubectl get jobs -n rag
```

```bash
kubectl get pods -n rag -w
```

**預期：**

Job 最終累積 4 次成功完成。

**查看 Logs：**

```bash
kubectl logs -n rag \
  -l batch.kubernetes.io/job-name=test-job \
  --prefix=true \
  --tail=-1
```

**預期看到：**

Start Completed

### 測試二：CronJob 定期建立 Job

**建立以下測試 CronJob：**

```yaml
apiVersion: batch/v1
kind: CronJob
metadata:
  name: test-cronjob
  namespace: rag
spec:
  schedule: "*/1 * * * *"
  timeZone: "Asia/Taipei"
  concurrencyPolicy: Forbid
  successfulJobsHistoryLimit: 2
  failedJobsHistoryLimit: 1
  jobTemplate:
    spec:
      template:
        spec:
          restartPolicy: Never
          containers:
            - name: worker
              image: busybox:1.36
              command: ["echo", "CronJob completed"]
```

**部署：**

```bash
kubectl apply -f test-cronjob.yaml
```

**查看：**

```bash
kubectl get cronjobs -n rag
```

```bash
kubectl get jobs -n rag -w
```

**預期：**

每分鐘依排程建立 Job。

**手動建立：**

```bash
kubectl create job test-manual \
  --from=cronjob/test-cronjob \
  -n rag
```

**查看：**

```bash
kubectl get jobs -n rag
```

```bash
kubectl logs job/test-manual -n rag
```

測試完成後， 可以刪除測試 CronJob 及相關測試 Job， 避免持續建立任務。

### 測試三：DaemonSet 的自動修復

**建立以下測試 DaemonSet：**

```yaml
apiVersion: apps/v1
kind: DaemonSet
metadata:
  name: test-monitor
  namespace: rag
spec:
  selector:
    matchLabels:
      app: test-monitor
  template:
    metadata:
      labels:
        app: test-monitor
    spec:
      containers:
        - name: monitor
          image: busybox:1.36
          command: ["sleep", "3600"]
```

**部署：**

```bash
kubectl apply -f test-daemonset.yaml
```

**查看：**

```bash
kubectl get daemonsets -n rag
```

```bash
kubectl get pods -n rag -l app=test-monitor -o wide
```

**預期：**

每台符合條件的 Node 上， 存在一個 test-monitor Pod。

**手動刪除其中一個測試 Pod：**

```bash
kubectl delete pod <test-monitor-pod-name> -n rag
```

**持續查看：**

```bash
kubectl get pods -n rag -l app=test-monitor -o wide -w
```

**預期：**

DaemonSet Controller 自動建立替代 Pod， 恢復原本的期望狀態。

**測試前提：**

- Kubernetes Cluster 正常。
- BusyBox Image 可以取得。
- Node 符合部署條件。
- Cluster 具有足夠資源。
- 相關權限及 Namespace 已配置。

<a id="s26"></a>

## 十五、五種 Workload 完整比較

| 項目 | Deployment | StatefulSet | Job | CronJob | DaemonSet |
|----------------------------|------------|-------------|----------|-----------|-----------|
| apiVersion | apps/v1 | apps/v1 | batch/v1 | batch/v1 | apps/v1 |
| 持續執行 | 是 | 是 | 否 | 定期建立任務 | 是 |
| replicas | 有 | 有 | 無 | 無 | 無 |
| selector | 有 | 有 | 通常自動 | Job 自動 | 有 |
| template | 有 | 有 | 有 | Job 內 | 有 |
| jobTemplate | 無 | 無 | 無 | 有 | 無 |
| completions | 無 | 無 | 有 | Job 內 | 無 |
| parallelism | 無 | 無 | 有 | Job 內 | 無 |
| backoffLimit | 無 | 無 | 有 | Job 內 | 無 |
| schedule | 無 | 無 | 無 | 有 | 無 |
| volumeClaimTemplates | 無 | 有 | 無 | 無 | 無 |
| nodeSelector | 可使用 | 可使用 | 可使用 | 可使用 | 可使用 |
| ConfigMap | 可使用 | 可使用 | 可使用 | 可使用 | 可使用 |
| Secret | 可使用 | 可使用 | 可使用 | 可使用 | 可使用 |
| Volume | 可使用 | 可使用 | 可使用 | 可使用 | 可使用 |
| PVC | 可使用 | 可使用 | 可使用 | 可使用 | 可使用 |
| 穩定 Pod 序號 | 否 | 是 | 非主要功能 | 非主要功能 | 否 |
| 每個符合條件 Node 一個 Pod | 否 | 否 | 否 | 否 | 是 |

### Controller 管理關係

```text
Deployment
↓ ReplicaSet
↓ Pod
```

```text
StatefulSet
↓ Pod
↓ 專屬 PVC（使用 volumeClaimTemplates 時）
```

```text
Job
↓ Pod
↓ 任務成功完成
```

```text
CronJob
↓ Job
↓ Pod
↓ 任務成功完成
```

```text
DaemonSet
↓ 每台符合條件的 Node
↓ 各自的 Pod
```

<a id="s27"></a>

## 十六、RAG 系統 Workload 整合規劃

### 1. 持續提供服務的元件

```text
Frontend Deployment
↓ Frontend Pods
```

```text
FastAPI Deployment
↓ FastAPI Pods
```

```text
Embedding Deployment
↓ Embedding Pods
```

```text
vLLM Deployment
↓ GPU Inference Pods
```

以上服務通常需要搭配 Service， 提供穩定存取入口。

### 2. 資料庫及持久化元件

```text
PostgreSQL StatefulSet
↓ PostgreSQL Pod
↓ PVC / PV
```

```text
Vector DB StatefulSet
↓ Vector DB Pod
↓ PVC / PV
```

StatefulSet 不會自動配置資料庫複寫。

正式高可用架構需要額外設計。

### 3. 一次性任務

```text
Document Processing Job
↓ Worker Pods
↓ PDF 文字抽取
↓ Chunking
↓ Embedding
↓ Vector DB
```

```text
Database Migration Job
↓ Migration Container
↓ PostgreSQL Schema Migration
↓ 任務完成
```

```text
Batch Embedding Job
↓ 批次處理大量文件
↓ 任務完成
```

### 4. 定期任務

```text
PostgreSQL Backup CronJob
↓ 每天凌晨建立 Backup Job
↓ 備份 PostgreSQL
↓ Backup PVC / 獨立備份儲存
```

```text
Document Refresh CronJob
↓ 每 30 分鐘建立 Document Refresh Job
↓ 檢查新增或修改的文件
↓ 更新 Vector DB
```

```text
Cleanup CronJob
↓ 定期建立清理任務
↓ 依保留政策處理過期資料
```

### 5. 每台 Node 的基礎設施元件

```text
GPU Monitor DaemonSet
    ├── GPU Node 1：Monitor Pod
    ├── GPU Node 2：Monitor Pod
    └── GPU Node 3：Monitor Pod
```

```text
Node Log Collector DaemonSet
    ├── Worker Node 1：Log Collector
    ├── Worker Node 2：Log Collector
    └── Worker Node 3：Log Collector
```

各個 Pod 可以讀取所在 Node 的檔案， 再將資料送至集中式監控或 Log 儲存系統。

### 6. RAG 系統元件選擇總表

| RAG 系統元件 | 適合的 Workload |
|--------------------------|-----------------|
| Frontend | Deployment |
| FastAPI | Deployment |
| Embedding API | Deployment |
| vLLM Inference | Deployment |
| PostgreSQL | StatefulSet |
| Vector DB | StatefulSet |
| 長期執行的 Queue Worker | Deployment |
| 一次性批次 PDF 處理 | Job |
| 一次性批次 Embedding | Job |
| Database Migration | Job |
| 每日 PostgreSQL 備份 | CronJob |
| 定期更新 RAG 文件 | CronJob |
| 定期清理過期資料 | CronJob |
| GPU Monitor | DaemonSet |
| Node Monitor | DaemonSet |
| Node Log Collector | DaemonSet |

以上為目前學習階段的架構方向。

實際 Production 架構仍需要根據 應用程式特性、資料量、GPU 資源、 儲存需求及高可用需求調整。

<a id="s28"></a>

## 十七、本題核心觀念總整理

1. Deployment 負責維持應用程式持續運作。
2. StatefulSet 負責穩定 Pod 身分及儲存對應。
3. Job 負責讓指定任務成功完成。
4. CronJob 負責定時建立 Job。
5. DaemonSet 負責在每台符合條件的 Node

維持一個 Pod。

6. Job 與 CronJob 使用 batch/v1。
7. DaemonSet 使用 apps/v1。
8. Job 沒有 replicas。
9. completions 代表需要成功完成的次數。
10. parallelism 代表預期同時執行的 Pod 數量。
11. completions 不一定等於實際建立過的 Pod 總數。
12. Job 不需要等待整批 Pod 完成， 才能啟動下一個 Pod。
13. Kubernetes 不會自動分割 PDF 等業務任務。
14. 文件任務分配需要應用程式或工作佇列設計。
15. backoffLimit 代表 Job 的失敗重試限制。
16. restartPolicy 負責 Container 重啟策略。
17. Job 只允許 Never 或 OnFailure。
18. Job 不允許 Always。
19. Exit Code 0 通常代表程式成功完成。
20. 非零 Exit Code 通常代表程式失敗。
21. Job 完成後不會為了維持 Running 而持續建立 Pod。
22. Job 完成後，Job 與 Pod 資源不一定立即刪除。
23. CronJob 會先建立 Job，再由 Job 建立 Pod。
24. Cron Schedule 具有五個欄位。
25. Cron 欄位順序為分鐘、小時、日期、月份、星期。
26. */30 * * * * 代表每 30 分鐘執行一次。
27. CronJob 按照時鐘排程， 而不是按照上一次任務完成時間排程。
28. timeZone 可以指定 CronJob 使用的時區。
29. concurrencyPolicy 有 Allow、Forbid、Replace。
30. Forbid 避免同一 CronJob 的執行中任務重疊。
31. concurrencyPolicy 不是整個 Cluster 的全域鎖。
32. suspend: true 代表暫停後續排程。
33. suspend 不會自動停止已經執行中的 Job。
34. CronJob 修改 Image 不會自動更新既有 Job。
35. successfulJobsHistoryLimit 管理成功 Job 數量。
36. failedJobsHistoryLimit 管理失敗 Job 數量。
37. Job History 不代表實際備份檔案保留數量。
38. 備份檔案的保留政策需要另外設計。
39. CronJob 不能保證每次任務絕對只執行一次。
40. 正式任務程式需要考慮重試及冪等性。
41. DaemonSet 沒有 replicas。
42. DaemonSet 的期望 Pod 數量， 取決於符合部署條件的 Node 數量。
43. 新增符合條件的 Node， DaemonSet 會嘗試自動建立 Pod。
44. 刪除 DaemonSet Pod 後， Controller 會嘗試重新建立。
45. Node 不再符合條件時， DaemonSet 會移除對應的 Pod。
46. Deployment 單靠 replicas 無法保證每台 Node 一個 Pod。
47. selector.matchLabels 用來選擇 Pod。
48. nodeSelector 用來限制 Pod 可以部署的 Node。
49. nodeSelector 並不是 DaemonSet 專屬功能。
50. hostPath 可以讀取所在 Node 的檔案。
51. 不同 Node 的相同 hostPath 路徑， 不一定具有相同資料。
52. readOnly: true 代表掛載路徑不能寫入。
53. readOnly 預設為 false。
54. Worker 暫存目錄需要允許寫入。
55. 監控程式只需讀取 Node Log 時， 可以使用唯讀掛載。
56. 每個 Pod 的 emptyDir 是獨立的。
57. Pod 被刪除後，emptyDir 資料不會保留。
58. 長期保留的備份資料不應只儲存在 emptyDir。
59. Job、CronJob、DaemonSet 都可以使用 ConfigMap、Secret 及 Volume。
60. Job 與 CronJob 可以使用 PVC 保存任務輸出。
61. kubectl create job --from=cronjob 可以使用 CronJob 模板手動建立 Job。
62. 手動建立 Job 不會修改原本 CronJob 的排程。
63. 手動 Job 不一定受到原 CronJob 的 concurrencyPolicy 保護。
64. kubectl logs job/NAME 不應直接假設 會輸出所有相關 Pod 的 Logs。
65. 可以使用 Job Pod Label 查詢多個 Pod 的 Logs。
66. kubectl api-resources 可以查詢資源名稱及簡寫。
67. Job、CronJob、DaemonSet 都是 Namespace 層級資源。
68. Workload Controller 負責維持各自的期望狀態。
69. Kubelet 的 Container 重啟機制， 與 Controller 的 Pod 重建機制不同。
70. Kubernetes 負責管理任務執行， 但不會自動理解應用程式的業務邏輯。

<a id="s29"></a>

## 十八、最簡單的生活化記憶表

| 元件或欄位 | 小學生版理解 |
|------------------|----------------------------------|
| Deployment | 一直營業的商店 |
| StatefulSet | 每個學生都有固定學號及置物櫃 |
| Job | 完成一次作業 |
| CronJob | 每天固定時間交代作業 |
| DaemonSet | 每間符合條件的教室安排管理員 |
| completions | 總共需要完成幾份作業 |
| parallelism | 同時有幾個學生寫作業 |
| backoffLimit | 作業失敗可以重試的限制 |
| restartPolicy | 程式結束後是否重新執行 |
| schedule | 什麼時間開始作業 |
| timeZone | 使用哪個地區的時間 |
| concurrencyPolicy| 上一次作業沒完成時怎麼辦 |
| suspend | 暫停交代新作業 |
| jobTemplate | 作業內容及執行方式的模板 |
| nodeSelector | 指定在哪些教室安排學生 |
| readOnly | 只能看，不能修改 |
| Controller | 檢查期望狀態是否達成的管理員 |

**最簡單的記憶方式：**

**Deployment：**

一直做。

**StatefulSet：**

有固定身分地一直做。

**Job：**

做完就停止。

**CronJob：**

到時間就做。

**DaemonSet：**

每台符合條件的 Node 都要做。

<a id="s30"></a>

## 十九、最終評分

| 考核項目 | 滿分 | 最終得分 |
|----------------------------------|------|----------|
| A. Workload 選擇與觀念 | 20 | 20 |
| B. Job YAML 與行為判斷 | 25 | 25 |
| C. CronJob YAML 與排程 | 25 | 25 |
| D. DaemonSet YAML 與行為判斷 | 20 | 20 |
| E. 故障排查與 kubectl | 10 | 10 |
| 總分 | 100 | 100 |

**第一次得分：**

92 分。

**第二次得分：**

100 分。

**最終結果：**

正式通過。

不需要補考。

**目前為：**

- 核心觀念驗收。
- 手寫 YAML 驗收。
- Kubernetes 元件選擇驗收。
- kubectl 指令驗收。
- 基礎故障排查驗收。

**尚未實際驗證：**

- Kubernetes Cluster 部署。
- Job 並行處理。
- CronJob 排程執行。
- PostgreSQL 備份及復原。
- DaemonSet 自動修復。
- GPU 監控。
- 實際 Image 與 Python 程式。

<a id="s31"></a>

## 二十、課程進度

第一階段：基礎元件理解

10 / 10 題，已完成。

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
| 9 | Probe 與部署更新機制 | 下一題 |
| 10 | 完整 FastAPI 部署實戰 | 尚未完成 |
