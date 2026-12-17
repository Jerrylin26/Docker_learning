# 第二階段｜第 7 題：Storage 與 StatefulSet

> **第一次得分：** 81 / 100　｜　**第二次得分：** 98 / 100　｜　**第三次得分：** 100 / 100　｜　**學習狀態：** 已通過

<details>
<summary>章節導覽</summary>

- [一、為什麼 Kubernetes 需要 Storage？](#s1)
- [二、Volume 與 VolumeMount](#s2)
- [三、常見 Volume 類型](#s3)
- [情境 A：Storage 觀念與情境判斷（20 分）](#s4)
- [情境 B：Volume 與 VolumeMount YAML（20 分）](#s5)
- [四、PV、PVC 與 StorageClass](#s6)
- [情境 C：PVC 與 Deployment 整合（20 分）](#s7)
- [五、Deployment 與 StatefulSet](#s8)
- [情境 D：PostgreSQL StatefulSet（30 分）](#s9)
- [情境 E：故障排查與 kubectl（10 分）](#s10)
- [額外問題 1：ConfigMap 使用 envFrom 與 Volume 有何差異？](#s11)
- [額外問題 2：config.yaml 後面的 "|" 是什麼？](#s12)
- [額外問題 3：command: ["sleep", "3600"] 要做什麼？](#s13)
- [額外問題 4：為什麼看不到其他 YAML 使用 PV？](#s14)
- [額外問題 5：StorageClass 有哪幾種類型？](#s15)
- [額外問題 6：StorageClass 是自己寫 YAML 還是有預設？](#s16)
- [額外問題 7：D-1 的 port 與 targetPort 分別指誰？](#s17)
- [額外問題 8：D-2 算是在使用 PVC 嗎？](#s18)
- [額外問題 9：PostgreSQL 不會自動同步，那如何解決？](#s19)
- [額外問題 10：ConfigMap Volume 更新後需要重啟嗎？](#s20)
- [六、ConfigMap、Secret、PVC 的引用語法整理](#s21)
- [七、本題曾經犯過的錯誤](#s22)
- [八、Kubernetes Resource 與 Namespace](#s23)
- [九、完整 kubectl 指令整理](#s24)
- [十、實際資料持久化測試流程](#s25)
- [十一、本題核心觀念總整理](#s26)
- [十二、最簡單的生活化記憶表](#s27)
- [十三、目前 RAG 系統中的元件整合](#s28)
- [十四、目前已學會的 Kubernetes 元件分工](#s29)
- [十五、最終評分](#s30)
- [十六、課程進度](#s31)

</details>

<a id="s1"></a>

## 一、為什麼 Kubernetes 需要 Storage？

假設 PostgreSQL Pod 已經儲存了 10,000 筆使用者資料。

如果資料只存在 Container 自己的可寫入層， 當 Container 被 Kubernetes 重新建立時， 資料就可能消失。

**沒有持久化儲存：**

```text
PostgreSQL
Pod
    ↓
Container 內部資料：10,000 筆
    ↓
Pod 被刪除
    ↓
新 PostgreSQL
Pod
    ↓
原本資料無法取得
```

**有持久化儲存：**

```text
PostgreSQL
Pod
    ↓
PVC
    ↓
PV
    ↓
實際儲存空間：10,000 筆資料
```

**Pod 被刪除重建後：**

```text
新 PostgreSQL
Pod
    ↓
原本的 PVC
    ↓
原本的 PV
    ↓
重新取得 10,000 筆資料
```

**前提：**

- PVC 沒有被刪除。
- 底層儲存正常。
- 資料已經正確寫入持久化儲存。
- 新 Pod 可以正常掛載原本的儲存空間。

**重要觀念：**

持久化儲存不等於備份。

**即使使用 PVC， 資料仍然可能因為以下原因遺失：**

- 硬碟損壞。
- 使用者誤刪資料。
- 資料庫損毀。
- 儲存系統故障。
- PVC 被刪除且觸發底層儲存回收。
- 應用程式錯誤。

正式環境仍需要 Backup 與 Restore。

<a id="s2"></a>

## 二、Volume 與 VolumeMount

Volume 是提供給 Container 使用的資料來源或儲存空間。

VolumeMount 是定義 Container 從哪個路徑 使用這個 Volume。

**小學生版理解：**

```text
Container = 教室
Python
程式 = 學生
Volume = 置物櫃
VolumeMount = 使用置物櫃的入口
mountPath = 置物櫃在教室中的位置
```

**YAML 範例：**

```yaml
apiVersion: v1
kind: Pod
metadata:
  name: worker
  namespace: rag
spec:
  containers:
    - name: worker
      image: busybox:1.36
      command: ["sleep", "3600"]
      volumeMounts:
        - name: temp-storage
          mountPath: /app/data
  volumes:
    - name: temp-storage
      emptyDir: {}
```

**欄位說明：**

| 欄位 | 用途 |
|--------------|------------------------------|
| volumes | 定義資料來源 |
| volumeMounts | 定義 Container 如何使用 Volume |
| mountPath | Container 內部的掛載路徑 |
| name | 將 Volume 與 VolumeMount 連接 |

**關聯方式：**

```yaml
volumeMounts:
  - name: temp-storage
    mountPath: /app/data
volumes:
  - name: temp-storage
    emptyDir: {}
```

兩邊的 name 必須相同。

volumeMounts.name = volumes.name

**YAML 層級：**

```yaml
spec:
  containers:
    - name: worker
      volumeMounts:
        ...
  volumes:
    ...
```

volumeMounts 屬於 Container。

volumes 屬於 Pod。

**如果是 Deployment：**

```yaml
spec:
  template:
    spec:
      containers:
        - name: worker
          volumeMounts:
            ...
      volumes:
        ...
```

**注意：**

mountPath 是 Container 看見的路徑， 不一定是實際硬碟所在的位置。

<a id="s3"></a>

## 三、常見 Volume 類型

### 1. Container 可寫入層

Container 本身就可以寫入檔案， 不一定需要額外的 Volume。

**例如：**

/app/data/hello.txt

如果這個路徑沒有掛載 Volume， 檔案通常就存在 Container 自己的可寫入層。

當 Kubernetes 重新建立 Container 時， 原本的可寫入層資料不會保留。

### 2. emptyDir

emptyDir 是 Pod 專屬的臨時儲存空間。

**小學生版：**

學校提供給某個學生一個臨時置物櫃。

只要學生還在這間教室， 就可以繼續使用。

學生離開且置物櫃被回收後， 下一個學生會取得新的空櫃子。

**適合：**

- PDF 暫存檔。
- 圖片處理暫存檔。
- 文件切割中間結果。
- 同一個 Pod 內多個 Container 共用檔案。
- 可以重新產生的暫時資料。

**RAG 情境：**

```text
Worker 下載 PDF
    ↓
存入 emptyDir
    ↓
PDF 文字抽取
    ↓
Chunking
    ↓
Embedding
    ↓
資料寫入 Vector DB
    ↓
暫存檔不再需要
```

**YAML：**

```yaml
volumes:
  - name: temp-data
    emptyDir: {}
volumeMounts:
  - name: temp-data
    mountPath: /app/temp
```

**Container 重啟：**

原本 Pod 還存在，因此資料保留。

**Pod 被刪除：**

emptyDir 資料會消失。

**Pod 移至其他 Node：**

```text
實際上是建立替代 Pod， 原本 emptyDir 資料不會跟過去。
emptyDir: {}
```

其中 {} 代表使用預設設定的空物件。

不是代表這個 Volume 永遠只能存放空資料。

emptyDir 預設使用 Node 的本機儲存。

**也可以使用記憶體：**

```yaml
emptyDir:
  medium: Memory
```

但使用記憶體會涉及記憶體資源消耗， 不能無限制存放大型檔案。

### 3. hostPath

hostPath 是直接使用 Worker Node 上的檔案或資料夾。

**假設 GPU Server 1：**

```text
/mnt/data/
├── model.bin
└── hello.txt
```

**Container 掛載設定：**

```yaml
volumeMounts:
  - name: model-storage
    mountPath: /app/data
volumes:
  - name: model-storage
    hostPath:
      path: /mnt/data
      type: DirectoryOrCreate
```

**Container 看到：**

```text
/app/data/
├── model.bin
└── hello.txt
```

**兩個路徑的關係：**

Worker  
Node：/mnt/data  
Container：/app/data

它們透過 Volume 掛載連接起來。

**如果 Container 寫入：**

/app/data/test.txt

**Node 上對應的資料夾會出現：**

/mnt/data/test.txt

前提是 Container 有寫入權限。

**hostPath 適合：**

- 讀取 Node 的 /var/log。
- 監控 Node 的特定檔案。
- 使用預先下載的本機模型檔案。
- 特定單節點測試情境。

**hostPath 的問題：**

**假設：**

GPU Server 1： /mnt/data/model.bin

GPU Server 2： /mnt/data/ 沒有 model.bin

Pod 原本部署於 GPU Server 1， 之後被替換到 GPU Server 2。

**雖然掛載路徑一樣：**

```yaml
hostPath:
  path: /mnt/data
```

但實際使用的是不同 Server 的資料夾。

因此 GPU Server 1 的資料不會自動出現在 Server 2。

**重要觀念：**

相同路徑不等於相同資料。

hostPath 不會自動同步不同 Node 的資料。

**安全注意：**

hostPath 可能讓 Container 存取 Node 的敏感檔案。

應限制掛載路徑及使用權限。

不建議將一般多節點 Production 資料庫 直接建立在沒有額外管理機制的 hostPath 上。

### 4. ConfigMap Volume

將 ConfigMap 裡面的一般設定變成檔案， 提供給 Container 使用。

**ConfigMap：**

```yaml
data:
  LOG_LEVEL: "INFO"
  MAX_TOKENS: "4096"
```

**Pod Volume：**

```yaml
volumes:
  - name: app-config
    configMap:
      name: rag-config
```

**Container VolumeMount：**

```yaml
volumeMounts:
  - name: app-config
    mountPath: /etc/config
    readOnly: true
```

**Container 看到：**

```text
/etc/config/
├── LOG_LEVEL
└── MAX_TOKENS
```

**LOG_LEVEL 檔案內容：**

INFO

**MAX_TOKENS 檔案內容：**

4096

**適合：**

- config.yaml
- config.json
- nginx.conf
- application.properties
- 一般應用程式設定檔

### 5. Secret Volume

將 Secret 裡面的敏感資訊變成檔案。

**Secret：**

```yaml
stringData:
  DB_PASSWORD: "demo-password"
  API_KEY: "demo-key"
```

**Pod Volume：**

```yaml
volumes:
  - name: app-secret
    secret:
      secretName: rag-secret
```

**Container VolumeMount：**

```yaml
volumeMounts:
  - name: app-secret
    mountPath: /etc/secrets
    readOnly: true
```

**Container 看到：**

```text
/etc/secrets/
├── DB_PASSWORD
└── API_KEY
```

**適合：**

- TLS 憑證。
- TLS 私鑰。
- SSH Private Key。
- 需要以檔案讀取的敏感設定。

**注意：**

Secret Volume 中提供的是解碼後的原始資料， 不是 Base64 字串。

### 6. PersistentVolumeClaim（PVC）

PVC 是向 Kubernetes 申請持久化儲存的資源。

**小學生版：**

向學校申請一個長期使用的置物櫃。

就算換教室， 只要儲存系統支援， 仍然可以使用原本的置物櫃。

**適合：**

- PostgreSQL 資料。
- Vector DB 資料。
- 使用者上傳的文件。
- 需要保留的模型檔案。
- 應用程式的持久化資料。

**如果底層儲存支援跨 Node 重新掛載：**

```text
Node 1 的 PostgreSQL
Pod
    ↓
PVC
    ↓
PV / Storage
```

**Pod 在 Node 2 重建：**

```text
Node 2 的 PostgreSQL
Pod
    ↓
原本 PVC
    ↓
原本 PV / Storage
```

PVC 不代表一定可以跨 Node 使用。

是否支援跨 Node， 取決於實際 Storage、CSI Driver、 Volume 拓撲及存取模式。

### 7. Volume 類型總比較

| Volume 類型 | 小學生版比喻 | 主要用途 |
|--------------------|--------------------|----------------|
| Container 可寫入層 | 學生自己的草稿紙 | 臨時檔案 |
| emptyDir | 臨時置物櫃 | 暫存檔案 |
| hostPath | 固定教室的置物櫃 | Node 檔案 |
| ConfigMap Volume | 老師發的設定說明書 | 一般設定檔 |
| Secret Volume | 敏感資料文件袋 | 憑證、私鑰 |
| PVC | 長期租用的置物櫃 | 持久化資料 |

它們不是不同種類的實體硬碟。

而是 Kubernetes 提供的不同資料來源 及儲存使用方式。

<a id="s4"></a>

## 情境 A：Storage 觀念與情境判斷（20 分）

### A-1. 選擇適當的 Volume

| 使用情境 | 正確答案 |
|-----------------------------|------------------|
| Worker 暫存正在處理的 PDF | emptyDir |
| PostgreSQL 儲存使用者資料 | PVC |
| 監控程式讀取 Node /var/log | hostPath |
| FastAPI 讀取 config.yaml | ConfigMap Volume |
| HTTPS 程式讀取私鑰檔案 | Secret Volume |

### A-2. 資料是否會保留？

**假設：**

- 底層儲存正常。
- 資料已經成功寫入。
- 沒有額外的資料清理。
- PVC 沒有被刪除。
- hostPath 在同一 Node 重建時使用相同路徑。
- PVC 所使用的儲存支援跨 Node 重新掛載。

| 儲存方式 | Container 重啟 | Pod 刪除重建 | 移至其他 Node |
|--------------------|----------------|-------------|---------------|
| Container 可寫入層 | 否 | 否 | 否 |
| emptyDir | 是 | 否 | 否 |
| hostPath | 是 | 是* | 否 |
| PVC（支援跨 Node） | 是 | 是 | 是 |

* hostPath 必須重新部署至同一個 Node，

並使用相同的路徑。

**注意：**

Container 重啟在本題是指 Kubernetes 重新建立 Container， 而不是只重新執行 Container 內部的某個程式。

Pod 並不會直接帶著自己的檔案搬到其他 Node。

Kubernetes 通常是在其他 Node 建立替代 Pod。

hostPath 資料在其他 Node 無法取得， 不代表原本 Node 上的資料一定被刪除了。

### A-3. 觀念問題

**Q1：PV 與 PVC 分別負責什麼？**

**答案：**

PV： 代表已配置或可提供的持久化儲存的 Kubernetes 資源。

PVC： 向 Kubernetes 申請儲存空間的資源。

**Q2：StorageClass 是真正儲存資料的硬碟嗎？**

**答案：**

不是。

StorageClass 是儲存空間的配置方案。

它可以指定 Provisioner、儲存參數、 Volume Binding Mode 及回收策略等設定。

**Q3：ReadWriteOnce 是否代表只能有一個 Pod 使用 Volume？**

**答案：**

不是。

ReadWriteOnce 指的是單一 Node 可以讀寫。

同一個 Node 上的多個 Pod， 可能同時掛載同一個 RWO Volume。

如果需要限定單一 Pod 使用， 可以視儲存驅動支援情況使用 ReadWriteOncePod。

**Q4：使用 PVC 是否代表資料永遠不會遺失？**

**答案：**

不是。

資料仍可能因為硬碟損壞、 資料誤刪及儲存系統故障而遺失。

PVC 不能取代備份。

本情境最終得分：20 / 20

<a id="s5"></a>

## 情境 B：Volume 與 VolumeMount YAML（20 分）

### B-1. emptyDir（10 分）

**需求：**

| 項目 | 需求 |
|----------------|-------------------|
| Pod Name | document-worker |
| Namespace | rag |
| Container Name | worker |
| Image | busybox:1.36 |
| Command | ["sleep", "3600"] |
| Volume Name | temp-data |
| Volume 類型 | emptyDir |
| Mount Path | /app/temp |

**完整正確 YAML：**

```yaml
apiVersion: v1
kind: Pod
metadata:
  name: document-worker
  namespace: rag
spec:
  containers:
    - name: worker
      image: busybox:1.36
      command: ["sleep", "3600"]
      volumeMounts:
        - name: temp-data
          mountPath: /app/temp
  volumes:
    - name: temp-data
      emptyDir: {}
```

**部署後：**

Container 可以在 /app/temp 儲存暫存資料。

**例如：**

```text
/app/temp/
├── document.pdf
├── extracted.txt
└── chunks.json
```

當 Pod 被刪除重建時， 原本 emptyDir 的資料不會保留。

### B-2. ConfigMap 與 Secret Volume（10 分）

**需求：**

| 項目 | 需求 |
|------------------------|-------------------|
| Pod Name | config-worker |
| Namespace | rag |
| Container Name | worker |
| Image | busybox:1.36 |
| Command | ["sleep", "3600"] |
| ConfigMap | rag-config |
| ConfigMap Volume Name | app-config |
| ConfigMap Mount Path | /etc/config |
| Secret | rag-secret |
| Secret Volume Name | app-secret |
| Secret Mount Path | /etc/secrets |
| 掛載權限 | readOnly: true |

**完整正確 YAML：**

```yaml
apiVersion: v1
kind: Pod
metadata:
  name: config-worker
  namespace: rag
spec:
  containers:
    - name: worker
      image: busybox:1.36
      command: ["sleep", "3600"]
      volumeMounts:
        - name: app-config
          mountPath: /etc/config
          readOnly: true
        - name: app-secret
          mountPath: /etc/secrets
          readOnly: true
  volumes:
    - name: app-config
      configMap:
        name: rag-config
    - name: app-secret
      secret:
        secretName: rag-secret
```

**掛載結果：**

```text
/etc/
├── config/
│   ├── EMBEDDING_URL
│   ├── VLLM_URL
│   ├── DB_HOST
│   ├── DB_PORT
│   ├── LOG_LEVEL
│   └── MAX_TOKENS
│
└── secrets/
    ├── DB_USERNAME
    ├── DB_PASSWORD
    └── API_KEY
```

**Q：Container 可以透過哪個路徑讀取 LOG_LEVEL？**

**答案：**

```text
/etc/config/LOG_LEVEL
```

**Q：Container 可以透過哪個路徑讀取 DB_PASSWORD？**

**答案：**

```text
/etc/secrets/DB_PASSWORD
```

**Python 讀取方式：**

```python
with open("/etc/config/LOG_LEVEL") as f:
    log_level = f.read()
with open("/etc/secrets/DB_PASSWORD") as f:
    db_password = f.read()
```

**注意：**

mountPath 是掛載資料夾的位置。

ConfigMap 或 Secret 的 Key， 預設就是掛載後的檔案名稱。

本情境最終得分：20 / 20

<a id="s6"></a>

## 四、PV、PVC 與 StorageClass

### 1. 三個元件的關係

```text
Pod
    ↓
VolumeMount
    ↓
Volume
    ↓
PVC
    ↓
PV
    ↓
底層 Storage
```

StorageClass 負責定義儲存配置方式。

Provisioner 根據 StorageClass 與 PVC 的需求， 配置底層儲存及 PV。

**小學生版：**

假設你想要租用倉庫。

PVC： 填寫倉庫申請單。

PV： 代表分配給你的倉庫。

StorageClass： 倉庫的配置方案。

Provisioner： 負責分配或建立倉庫的管理員。

底層 Storage： 真正存在的倉庫。

Pod： 使用倉庫的人。

### 2. PersistentVolume（PV）

**以下為單節點教學範例：**

```yaml
apiVersion: v1
kind: PersistentVolume
metadata:
  name: demo-pv
spec:
  capacity:
    storage: 20Gi
  accessModes:
    - ReadWriteOnce
  persistentVolumeReclaimPolicy: Retain
  storageClassName: manual
  hostPath:
    path: /mnt/demo-data
    type: DirectoryOrCreate
```

**欄位說明：**

| 欄位 | 意義 |
|-------------------------------|----------------|
| capacity.storage | 儲存容量 |
| accessModes | 存取模式 |
| persistentVolumeReclaimPolicy | 回收策略 |
| storageClassName | 儲存類別 |
| hostPath.path | Node 資料路徑 |

**注意：**

PV 是 Cluster 層級資源。

不需要設定 Namespace。

此 hostPath PV 只用於理解 YAML 結構。

不適合直接用於多節點 Production 資料庫。

另外，hostPath PV 所宣告的容量不等於 自動對 Node 資料夾施加實際容量限制。

### 3. PersistentVolumeClaim（PVC）

```yaml
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: demo-pvc
  namespace: rag
spec:
  accessModes:
    - ReadWriteOnce
  storageClassName: manual
  resources:
    requests:
      storage: 20Gi
```

**PVC 表示：**

我要申請 20Gi 的持久化儲存空間。

使用 manual 儲存類別。

存取模式為 ReadWriteOnce。

PVC 屬於 Namespace。

### 4. Pod 使用 PVC

```yaml
apiVersion: v1
kind: Pod
metadata:
  name: database-demo
  namespace: rag
spec:
  containers:
    - name: database
      image: busybox:1.36
      command: ["sleep", "3600"]
      volumeMounts:
        - name: database-storage
          mountPath: /app/data
  volumes:
    - name: database-storage
      persistentVolumeClaim:
        claimName: demo-pvc
```

**名稱對應：**

volumeMounts.name： database-storage

volumes.name： database-storage

persistentVolumeClaim.claimName： demo-pvc

**注意：**

Pod Volume 的名稱可以與 PVC 名稱不同。

但是 claimName 必須對應實際的 PVC 名稱。

### 5. Static Provisioning（靜態配置）

管理者先建立 PV。

使用者再建立 PVC。

Kubernetes 根據條件將 PVC 與 PV 綁定。

**流程：**

```text
管理者建立底層儲存及 PV
    ↓
使用者建立 PVC
    ↓
Kubernetes 尋找符合條件的 PV
    ↓
PVC 與 PV 綁定
    ↓
Pod 掛載使用
```

### 6. Dynamic Provisioning（動態配置）

管理者事先安裝儲存系統及 Provisioner。

建立 StorageClass。

使用者只需要建立 PVC。

**流程：**

```text
安裝儲存系統
    ↓
建立 StorageClass
    ↓
使用者建立 PVC
    ↓
Provisioner 配置儲存及 PV
    ↓
PVC 與 PV 綁定
    ↓
Pod 掛載使用
```

使用 Dynamic Provisioning 時， 通常不需要自己撰寫每一份 PV YAML。

**注意：**

Dynamic Provisioning 並不是 Kubernetes 可以無中生有產生實體硬碟。

底層必須已經具有可用的儲存資源。

### 7. Access Modes（存取模式）

| 模式 | 簡寫 | 用途 |
|-------------------|------|--------------------------|
| ReadWriteOnce | RWO | 單一 Node 讀寫 |
| ReadOnlyMany | ROX | 多個 Node 唯讀 |
| ReadWriteMany | RWX | 多個 Node 讀寫 |
| ReadWriteOncePod | RWOP | 限定單一 Pod 讀寫 |

RWO 的 Once 指的是 Node， 不是 Pod 數量。

RWOP 需要相應 CSI Volume 及驅動支援。

**注意：**

Access Mode 不代表應用程式一定可以安全地 同時讀寫相同檔案。

例如 PostgreSQL 不應讓多個獨立實例 直接同時讀寫相同資料目錄。

### 8. Reclaim Policy（回收策略）

| 策略 | PVC 刪除後的行為 |
|--------|----------------------------------|
| Retain | 保留 PV 與底層資料，等待人工處理 |
| Delete | 支援時刪除 PV 及對應底層儲存 |

**注意：**

Reclaim Policy 主要涉及 PVC 被刪除、 PV 被釋放後的行為。

不是單純刪除 Pod 時的行為。

<a id="s7"></a>

## 情境 C：PVC 與 Deployment 整合（20 分）

**假設 Cluster 已存在：**

StorageClass：fast-storage

且支援 Dynamic Provisioning。

### C-1. 撰寫 PVC（8 分）

**需求：**

| 項目 | 需求 |
|-----------------|---------------|
| PVC Name | document-pvc |
| Namespace | rag |
| StorageClass | fast-storage |
| Access Mode | ReadWriteOnce |
| Storage Request | 50Gi |

**完整正確 YAML：**

```yaml
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: document-pvc
  namespace: rag
spec:
  accessModes:
    - ReadWriteOnce
  storageClassName: fast-storage
  resources:
    requests:
      storage: 50Gi
```

### C-2. 撰寫 Deployment（12 分）

**需求：**

| 項目 | 需求 |
|-----------------|----------------|
| Deployment Name | document-service |
| Namespace | rag |
| Replicas | 1 |
| Selector | app: document |
| Pod Label | app: document |
| Container Name | document |
| Image | rag-document:v1 |
| Container Port | 8000 |
| PVC | document-pvc |
| Volume Name | document-data |
| Mount Path | /app/documents |

**完整正確 YAML：**

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: document-service
  namespace: rag
spec:
  replicas: 1
  selector:
    matchLabels:
      app: document
  template:
    metadata:
      labels:
        app: document
    spec:
      containers:
        - name: document
          image: rag-document:v1
          ports:
            - containerPort: 8000
          volumeMounts:
            - name: document-data
              mountPath: /app/documents
      volumes:
        - name: document-data
          persistentVolumeClaim:
            claimName: document-pvc
```

**完整關聯：**

```text
Deployment：document-service
    ↓
ReplicaSet
    ↓
Document
Pod
    ↓
Container：document
    ↓
/app/documents
    ↓
Volume：document-data
    ↓
PVC：document-pvc
    ↓
PV
    ↓
實際 Storage
```

**StorageClass：**

fast-storage

負責定義如何配置這份 50Gi 儲存。

**注意：**

Deployment 也可以使用持久化儲存。

並不是只有 StatefulSet 才能使用 PVC。

本情境最終得分：20 / 20

<a id="s8"></a>

## 五、Deployment 與 StatefulSet

### 1. Deployment

**假設有三個 FastAPI Pod：**

fastapi-7bc9-abc fastapi-7bc9-def fastapi-7bc9-ghi

Pod 被刪除重建後， 通常會取得不同名稱。

**Deployment 適合：**

- FastAPI。
- Frontend。
- Embedding API。
- vLLM 推論服務。
- 一般無狀態 Worker。

前提是應用程式的狀態與儲存需求 符合所採用的部署方式。

### 2. StatefulSet

**假設有三個 PostgreSQL Pod：**

postgres-0 postgres-1 postgres-2

每個 Pod 都有穩定的序號及身分。

可以搭配 volumeClaimTemplates， 讓每個 Pod 都擁有對應的 PVC。

**例如：**

```text
postgres-0
    ↓
postgres-data-postgres-0
```

```text
postgres-1
    ↓
postgres-data-postgres-1
```

```text
postgres-2
    ↓
postgres-data-postgres-2
```

**當 postgres-0 被刪除後：**

StatefulSet 重新建立 postgres-0。

新 Pod 可以使用原本的 PVC。

**注意：**

Pod 名稱相同，不代表它仍然是原本的 Pod 物件。

Pod UID 及 Pod IP 仍然可能改變。

### 3. Deployment 與 StatefulSet 比較

| 項目 | Deployment | StatefulSet |
|-------------------------|------------|-------------|
| 可以使用 PVC | 是 | 是 |
| Pod 名稱具有固定序號 | 否 | 是 |
| 自動建立每個 Pod 的 PVC | 無內建模板 | 是 |
| 管理 Pod 的方式 | ReplicaSet | StatefulSet Controller |
| 預設依序建立 Pod | 否 | 是 |
| 穩定的網路身分 | 非主要功能 | 是 |
| 自動同步資料庫資料 | 否 | 否 |

Deployment 負責一般應用程式的部署與更新。

StatefulSet 負責有狀態應用程式的 穩定身分及儲存對應。

<a id="s9"></a>

## 情境 D：PostgreSQL StatefulSet（30 分）

### D-1. 撰寫 Headless Service（5 分）

**需求：**

| 項目 | 需求 |
|-------------|-------------------|
| Service Name| postgres-headless |
| Namespace | rag |
| 用途 | Headless Service |
| Selector | app: postgres |
| port | 5432 |
| targetPort | 5432 |

**完整正確 YAML：**

```yaml
apiVersion: v1
kind: Service
metadata:
  name: postgres-headless
  namespace: rag
spec:
  clusterIP: None
  selector:
    app: postgres
  ports:
    - port: 5432
      targetPort: 5432
```

**Headless Service 不需要特別設定：**

```yaml
type: ClusterIP
```

因為 ClusterIP 是預設 Service Type。

**真正讓 Service 成為 Headless 的設定是：**

```yaml
clusterIP: None
```

### D-2. 撰寫 StatefulSet（20 分）

**需求：**

| 項目 | 需求 |
|---------------------------|--------------------------|
| StatefulSet Name | postgres |
| Namespace | rag |
| Replicas | 1 |
| serviceName | postgres-headless |
| Selector | app: postgres |
| Pod Label | app: postgres |
| Container Name | postgres |
| Image | postgres:16 |
| Container Port | 5432 |
| volumeClaimTemplates Name | postgres-data |
| StorageClass | fast-storage |
| Storage Request | 20Gi |
| Access Mode | ReadWriteOnce |
| Mount Path | /var/lib/postgresql/data |

**環境變數：**

| Container 環境變數 | 資料來源 | Key |
|--------------------|------------|-------------|
| POSTGRES_USER | rag-secret | DB_USERNAME |
| POSTGRES_PASSWORD | rag-secret | DB_PASSWORD |
| POSTGRES_DB | 直接指定 | ragdb |

**完整正確 YAML：**

```yaml
apiVersion: apps/v1
kind: StatefulSet
metadata:
  name: postgres
  namespace: rag
spec:
  serviceName: postgres-headless
  replicas: 1
  selector:
    matchLabels:
      app: postgres
  template:
    metadata:
      labels:
        app: postgres
    spec:
      containers:
        - name: postgres
          image: postgres:16
          ports:
            - containerPort: 5432
          env:
            - name: POSTGRES_USER
              valueFrom:
                secretKeyRef:
                  name: rag-secret
                  key: DB_USERNAME
            - name: POSTGRES_PASSWORD
              valueFrom:
                secretKeyRef:
                  name: rag-secret
                  key: DB_PASSWORD
            - name: POSTGRES_DB
              value: "ragdb"
          volumeMounts:
            - name: postgres-data
              mountPath: /var/lib/postgresql/data
  volumeClaimTemplates:
    - metadata:
        name: postgres-data
      spec:
        accessModes:
          - ReadWriteOnce
        storageClassName: fast-storage
        resources:
          requests:
            storage: 20Gi
```

**完整資源關係：**

```text
Headless Service postgres-headless
    ↓
提供穩定網路身分
```

```text
Secret rag-secret
    ↓
提供 POSTGRES_USER 提供 POSTGRES_PASSWORD
```

```text
StatefulSet postgres
    ↓
PostgreSQL Pod postgres-0
    ↓
Container postgres
    ↓
/var/lib/postgresql/data
    ↓
Volume：postgres-data
    ↓
PVC：postgres-data-postgres-0
    ↓
PV
    ↓
20Gi 實際儲存空間
```

**注意事項：**

1. serviceName 必須對應 Headless Service 名稱。
2. selector 必須符合 Pod Label。
3. volumeMounts.name 必須對應 volumeClaimTemplates.metadata.name。
4. volumeClaimTemplates 與 template 位於相同層級。
5. 本題不需要另外撰寫 PostgreSQL 的 PVC YAML。
6. 本題不需要額外在 volumes 宣告 postgres-data。
7. StatefulSet Controller 會根據模板建立 PVC 及對應 Pod Volume。
8. PostgreSQL 需要的資料庫初始化設定 透過 env 提供。
9. PostgreSQL 實際的資料儲存路徑 必須正確掛載至持久化儲存。

**PostgreSQL 16 的資料儲存路徑：**

```text
/var/lib/postgresql/data
```

**注意：**

POSTGRES_USER、POSTGRES_PASSWORD、POSTGRES_DB 主要用於首次初始化資料庫。

如果原本 PVC 已經有初始化完成的資料庫， 修改這些環境變數不會自動修改既有資料庫。

實際部署也需要確認儲存權限及初始化目錄條件。

### D-3. StatefulSet 行為判斷（5 分）

**Q1：PostgreSQL Pod 的名稱會是什麼？**

**答案：**

postgres-0

**Q2：自動建立的 PVC 名稱會是什麼？**

**答案：**

postgres-data-postgres-0

**命名規則：**

<volumeClaimTemplates 名稱>-<Pod 名稱>

**Q3：刪除 postgres-0 後， 新建立的 Pod 名稱會改變嗎？**

**答案：**

不會。

**仍然是：**

postgres-0

**Q4：新建立的 Pod 是否會繼續使用原本 PVC？**

**答案：**

會。

前提是原本 PVC 仍存在且可以使用。

**Q5：如果將 replicas 從 1 增加到 3， PostgreSQL 是否會自動形成資料同步叢集？**

**答案：**

不會。

StatefulSet 只負責建立及管理 Pod， 並維持各個 Pod 的身分及儲存對應。

PostgreSQL 的資料複寫必須另外配置。

本情境最終得分：30 / 30

<a id="s10"></a>

## 情境 E：故障排查與 kubectl（10 分）

### E-1. 故障分析（4 分）

**假設：**

```bash
kubectl get pods -n rag
```

```text
NAME         READY   STATUS
postgres-0   0/1     Pending
```

```bash
kubectl get pvc -n rag
```

```text
NAME                       STATUS    STORAGECLASS
postgres-data-postgres-0   Pending   fast-storage
```

**已知：**

Cluster 不存在 fast-storage StorageClass。

也沒有符合條件的 PV。

**Q1：為什麼 PostgreSQL Pod 一直 Pending？**

**答案：**

PVC 已經成功建立。

但是沒有可用的儲存配置方案或符合條件的 PV， 讓 PVC 完成綁定。

因此 PostgreSQL Pod 無法取得所需的儲存空間。

**故障流程：**

```text
StatefulSet
    ↓
成功建立 PVC
    ↓
找不到 fast-storage
    ↓
沒有符合條件的 PV
    ↓
PVC 無法 Bound
    ↓
Pod 持續 Pending
```

**Q2：修改 Container Image 能解決嗎？**

**答案：**

不可以。

這是儲存配置問題， 不是 Container Image 的問題。

**Q3：應該如何解決？**

**答案：**

**方法一：**

建立正確的 StorageClass， 並安裝對應的儲存系統及 Provisioner。

**方法二：**

建立符合 PVC 條件的 PV。

**方法三：**

修正 PVC 所要求的儲存類別、 容量或存取模式等需求。

**注意：**

既有 PVC 的部分欄位具有修改限制。

不能假設修改 StorageClass 名稱後， 直接 kubectl apply 就一定成功。

如果必須重建 PVC， 應先確認資料保留與遷移方式。

不要直接刪除有正式資料的 PVC。

**故障排查順序：**

1. 查看 Pod。
2. 查看 PVC 是否 Bound。
3. 查看 StorageClass 是否存在。
4. 查看 PV 是否可用。
5. 查看 PVC Events。
6. 查看 Pod Events。
7. 修正底層儲存問題。
8. 確認 Pod 恢復 Running。

### E-2. kubectl 操作（6 分）

1. 查看所有 PV。

```bash
kubectl get pv
```

2. 查看 rag Namespace 的所有 PVC。

```bash
kubectl get pvc -n rag
```

3. 查看所有 StorageClass。

```bash
kubectl get storageclass
```

**簡寫：**

```bash
kubectl get sc
```

4. 查看 rag Namespace 的所有 StatefulSet。

```bash
kubectl get statefulset -n rag
```

**簡寫：**

```bash
kubectl get sts -n rag
```

5. 查看 postgres-data-postgres-0 PVC 詳細資訊。

```bash
kubectl describe pvc postgres-data-postgres-0 -n rag
```

6. 刪除 postgres-0 Pod，驗證 StatefulSet 重建。

```bash
kubectl delete pod postgres-0 -n rag
```

**注意：**

第 6 個操作只應在確認影響範圍的測試環境執行。

單副本 PostgreSQL 被刪除重建時， 服務可能會暫時中斷。

本情境最終得分：10 / 10

<a id="s11"></a>

## 額外問題 1：ConfigMap 使用 envFrom 與 Volume 有何差異？

**Q：同樣都是 ConfigMap， 為什麼有 envFrom 和 Volume 兩種方式？**

**答案：**

ConfigMap 是資料來源。

envFrom 與 Volume 是將資料提供給 Container 的不同方式。

**假設 ConfigMap：**

```yaml
apiVersion: v1
kind: ConfigMap
metadata:
  name: rag-config
  namespace: rag
data:
  LOG_LEVEL: "INFO"
  MAX_TOKENS: "4096"
```

### 方法一：envFrom

```yaml
containers:
  - name: fastapi
    image: rag-fastapi:v1
    envFrom:
      - configMapRef:
          name: rag-config
```

**Container 取得：**

```text
LOG_LEVEL=INFO
MAX_TOKENS=4096
```

**Python：**

```python
import os
log_level = os.getenv("LOG_LEVEL")
max_tokens = int(os.getenv("MAX_TOKENS"))
```

這些資料是環境變數， 不是掛載的檔案。

### 方法二：Volume

```yaml
spec:
  containers:
    - name: fastapi
      image: rag-fastapi:v1
      volumeMounts:
        - name: app-config
          mountPath: /etc/config
          readOnly: true
  volumes:
    - name: app-config
      configMap:
        name: rag-config
```

**Container 取得：**

```text
/etc/config/
├── LOG_LEVEL
└── MAX_TOKENS
```

**Python：**

```python
with open("/etc/config/LOG_LEVEL") as f:
    log_level = f.read()
with open("/etc/config/MAX_TOKENS") as f:
    max_tokens = int(f.read())
```

這些資料是檔案， 不是環境變數。

### envFrom 與 Volume 比較

| 項目 | envFrom | Volume |
|---------------------|---------------|------------|
| ConfigMap 資料來源 | 相同 | 相同 |
| Container 取得方式 | 環境變數 | 檔案 |
| Python 讀取 | os.getenv() | open() |
| 適合 API URL | 是 | 可以 |
| 適合 Port、數字設定 | 是 | 可以 |
| 適合完整設定檔 | 較不方便 | 是 |
| 適合 TLS 憑證檔案 | 較不方便 | 是 |
| 更新既有環境變數 | 不會 | 不適用 |
| 更新掛載檔案 | 不適用 | 通常會 |

**小學生版：**

**ConfigMap：**

老師準備的一份設定資料。

**envFrom：**

老師直接把設定值告訴學生。

**Volume：**

老師將設定寫在紙上， 讓學生自己讀取。

本質上是相同的資料， 只是取得方式不同。

<a id="s12"></a>

## 額外問題 2：config.yaml 後面的 "|" 是什麼？

**Q：config.yaml 後面的 "|" 不懂。**

config.yaml 和下面兩行變數有什麼關聯？

**例如：**

```yaml
data:
  config.yaml: |
    log_level: INFO
    max_tokens: 4096
```

**答案：**

"|" 是 YAML 的多行字串語法。

會將下面縮排的多行內容視為同一個字串， 並保留其中的換行。

**其中：**

**Key：**

config.yaml

**Value：**

```yaml
log_level: INFO
max_tokens: 4096
```

所以整份 data 裡面只有一個 Key。

並不是有三個 Key。

### 沒有使用 "|" 的情況

```yaml
data:
  LOG_LEVEL: "INFO"
  MAX_TOKENS: "4096"
```

**這裡有兩個 Key：**

LOG_LEVEL MAX_TOKENS

**掛載至 /etc/config 後：**

```text
/etc/config/
├── LOG_LEVEL
└── MAX_TOKENS
```

產生兩個檔案。

### 使用 "|" 的情況

```yaml
data:
  config.yaml: |
    log_level: INFO
    max_tokens: 4096
```

**這裡只有一個 Key：**

config.yaml

**掛載至 /etc/config 後：**

```text
/etc/config/
└── config.yaml
```

只會產生一個檔案。

**config.yaml 檔案內容：**

```yaml
log_level: INFO
max_tokens: 4096
```

### Python 如何讀取？

**使用 PyYAML：**

```python
import yaml
with open("/etc/config/config.yaml") as f:
    config = yaml.safe_load(f)
print(config["log_level"])
print(config["max_tokens"])
```

**輸出：**

INFO 4096

**注意：**

Kubernetes 不會解析 config.yaml 內部的設定邏輯。

Kubernetes 只是將多行文字提供給 Container。

真正解讀 log_level 及 max_tokens 的， 是應用程式本身。

### 可以建立其他檔案格式嗎？

可以。

**ConfigMap：**

```yaml
apiVersion: v1
kind: ConfigMap
metadata:
  name: worker-config
  namespace: rag
data:
  hello.txt: |
    Hello World.
    This is Kubernetes.
  config.json: |
    {
      "max_tokens": 4096,
      "timeout": 60
    }
  config.yaml: |
    log_level: INFO
    max_tokens: 4096
```

**掛載後：**

```text
/etc/config/
├── hello.txt
├── config.json
└── config.yaml
```

每個 Key 預設對應一個檔案。

每個 Value 對應該檔案的內容。

### 延伸練習

**假設：**

```yaml
data:
  LOG_LEVEL: "INFO"
  config.yaml: |
    max_tokens: 4096
    timeout: 60
```

**掛載至：**

```text
/etc/app
```

**Q1：總共會產生幾個檔案？**

**答案：**

兩個。

**Q2：完整檔案路徑？**

**答案：**

```text
/etc/app/LOG_LEVEL
```

/etc/app/config.yaml

**Q3：config.yaml 的內容？**

**答案：**

```yaml
max_tokens: 4096 timeout: 60
```

**Q4："|" 的用途？**

**答案：**

將多行文字視為同一個字串，並保留換行。

**Q5：Python 應該使用 os.getenv() 還是 open()？**

**答案：**

open()。

因為是透過 Volume 掛載成檔案。

<a id="s13"></a>

## 額外問題 3：command: ["sleep", "3600"] 要做什麼？

**Q：**

```yaml
command: ["sleep", "3600"]
```

是做什麼的？

**答案：**

**代表 Container 啟動後執行：**

sleep 3600

```text
3600
秒 = 1 小時。
```

為什麼需要 sleep？

**因為我們使用的是：**

busybox:1.36

BusyBox 是一個提供基本 Linux 工具的輕量 Image。

它不是 FastAPI， 也不是 RAG Worker。

本題只是想建立一個可供測試的 Container， 讓我們進入 Container 操作檔案。

Container 主要程式結束後， Container 就會停止。

因此執行 sleep 3600， 可以讓主要程式暫時持續執行。

**例如：**

```bash
kubectl exec -it document-worker -n rag -- sh
```

**進入 Container 後：**

cd /app/temp

```bash
echo "Hello Kubernetes" > hello.txt
```

ls

```bash
cat hello.txt
```

**結果：**

Hello Kubernetes

**常見 Linux 指令：**

| 指令 | 用途 |
|-------|--------------|
| sleep | 等待指定時間 |
| sh | 啟動 Shell |
| cd | 切換資料夾 |
| ls | 查看檔案 |
| cat | 讀取檔案內容 |
| echo | 輸出文字 |
| pwd | 查看目前路徑 |

正式 FastAPI 不需要使用 sleep。

**例如：**

```yaml
command:
  - uvicorn
args:
  - main:app
  - --host
  - 0.0.0.0
  - --port
  - "8000"
```

如果 Docker Image 本身已設定啟動指令， 則 Kubernetes YAML 可以省略 command。

**注意：**

Kubernetes 的 command 大致對應 Docker Image 的 ENTRYPOINT。

args 大致對應 CMD。

如果另外設定，可能覆蓋原本 Image 的啟動方式。

<a id="s14"></a>

## 額外問題 4：為什麼看不到其他 YAML 使用 PV？

**Q：**

看到 PVC 與 PV 的 YAML。

但是沒有看到其他 YAML 直接使用 PV。

它們到底如何連接？

**答案：**

Pod 不直接引用 PV。

Pod 引用 PVC。

Kubernetes 負責將 PVC 與符合條件的 PV 綁定。

### 第一步：建立 PV

```yaml
apiVersion: v1
kind: PersistentVolume
metadata:
  name: demo-pv
spec:
  capacity:
    storage: 20Gi
  accessModes:
    - ReadWriteOnce
  storageClassName: manual
  persistentVolumeReclaimPolicy: Retain
  hostPath:
    path: /mnt/demo-data
    type: DirectoryOrCreate
```

### 第二步：建立 PVC

```yaml
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: demo-pvc
  namespace: rag
spec:
  accessModes:
    - ReadWriteOnce
  storageClassName: manual
  resources:
    requests:
      storage: 20Gi
```

PVC 並沒有明確指定 demo-pv。

**但是它提出以下需求：**

容量：20Gi

StorageClass：manual

Access Mode：ReadWriteOnce

### 第三步：Kubernetes 自動尋找 PV

**假設 Cluster 有：**

| PV Name | Capacity | StorageClass | Access Mode |
|---------|----------|--------------|---------------|
| pv-a | 10Gi | manual | ReadWriteOnce |
| demo-pv | 20Gi | manual | ReadWriteOnce |
| pv-b | 50Gi | other | ReadWriteOnce |

**PVC 需求：**

20Gi / manual / ReadWriteOnce

**pv-a：**

容量不足，不符合需求。

**demo-pv：**

符合條件，可以綁定。

**pv-b：**

StorageClass 不同，不符合需求。

假設 demo-pv 可用且其他條件皆符合，

**Kubernetes 將：**

demo-pvc

**綁定至：**

demo-pv

### 第四步：Pod 使用 PVC

```yaml
volumes:
  - name: database-storage
    persistentVolumeClaim:
      claimName: demo-pvc
  volumeMounts:
  - name: database-storage
    mountPath: /app/data
```

**完整關聯：**

```text
Container：/app/data
    ↓
VolumeMount：database-storage
    ↓
Volume：database-storage
    ↓
PVC：demo-pvc
    ↓
PV：demo-pv
    ↓
Node：/mnt/demo-data
```

這是資源引用及掛載關係。

不是每次寫入檔案時， 都需要呼叫 Kubernetes API Server。

### 如何查看 PVC 綁定哪個 PV？

```bash
kubectl get pvc -n rag
```

**假設輸出：**

```text
NAME       STATUS   VOLUME    CAPACITY
demo-pvc   Bound    demo-pv   20Gi
```

VOLUME 就是對應的 PV 名稱。

**也可以：**

```bash
kubectl get pvc demo-pvc -n rag -o yaml
```

**綁定後可以看到類似：**

```yaml
spec:
  volumeName: demo-pv
```

### PVC 可以直接指定 PV 名稱嗎？

可以。

**例如：**

```yaml
spec:
  volumeName: demo-pv
  storageClassName: manual
  accessModes:
    - ReadWriteOnce
  resources:
    requests:
      storage: 20Gi
```

代表希望使用 demo-pv。

仍然必須符合相關綁定條件。

一般使用 Dynamic Provisioning 時， 不需要自行指定 PV。

<a id="s15"></a>

## 額外問題 5：StorageClass 有哪幾種類型？

**Q：**

STORAGECLASS 有哪幾種類型？

**答案：**

StorageClass 並沒有固定的 type 清單。

**不像 Service 有：**

- ClusterIP
- NodePort
- LoadBalancer
- ExternalName

StorageClass 的名稱通常由管理者自行定義。

**例如：**

- fast-storage
- local-ssd
- shared-nfs
- database-storage
- longhorn
- ceph-block

這些名稱本身沒有特殊意義。

**真正決定儲存配置方式的是：**

- provisioner
- parameters
- reclaimPolicy
- volumeBindingMode
- 底層儲存系統及驅動程式

### 常見儲存方案

| 儲存方案 | 實際儲存位置 | 跨 Node 能力 |
|---------------|------------------------|--------------------|
| Local Storage | Node 本機硬碟 | 通常不支援 |
| NFS | 網路檔案伺服器 | 支援 |
| Longhorn | 多 Node 分散式儲存 | 支援 |
| Ceph RBD | 分散式區塊儲存 | 支援重新掛載 |
| CephFS | 分散式檔案系統 | 支援多 Node 共用 |
| AWS EBS | AWS 雲端區塊儲存 | 受區域等條件限制 |
| Azure Disk | Azure 雲端磁碟 | 受區域等條件限制 |

以上都需要實際環境支援。

不是 Kubernetes 安裝後就一定具有這些方案。

### 方案一：Local Storage

```text
GPU Server 1
    ↓
SSD 1
```

```text
GPU Server 2
    ↓
SSD 2
```

```text
GPU Server 3
    ↓
SSD 3
```

每台 Server 擁有自己的硬碟。

資料不會自動同步。

**優點：**

- 架構簡單。
- 可利用高速本機 NVMe / SSD。
- 不一定需要透過網路存取。

**限制：**

- 資料與特定 Node 有關。
- Node 故障時資料可能無法取得。
- 不能假設其他 Node 可以重新掛載。

### 方案二：NFS

GPU Server 1 ──┐ GPU Server 2 ──┼── NFS Server GPU Server 3 ──┘

NFS Server 提供網路共用資料夾。

不同 Node 可以透過網路存取同一份資料。

**RAG 使用情境：**

- 共用 PDF。
- 共用上傳文件。
- 共用文件處理結果。
- 共用模型檔案。

**限制：**

- 依賴網路。
- 效能取決於 NFS Server 及網路。
- 單一 NFS Server 可能成為故障點。

### 方案三：Longhorn / Ceph

```text
GPU Server 1 + SSD GPU Server 2 + SSD GPU Server 3 + SSD
    ↓
分散式儲存系統
    ↓
提供 Kubernetes 持久化儲存
```

可以依照儲存系統的設定， 在多台機器之間分布或複寫資料。

**優點：**

- 可以提供跨 Node 儲存能力。
- 可依配置提供資料複寫。
- 有機會在部分硬體故障時維持儲存可用性。

**限制：**

- 架構較複雜。
- 會使用 CPU、Memory、Disk、Network 資源。
- 仍需要備份與容量規劃。

### 對未來 RAG 系統的用途

| RAG 資料 | 可評估的儲存方案 |
|-------------------|-----------------------------|
| PDF 暫存檔 | emptyDir |
| 本機模型快取 | Local Storage、hostPath 等 |
| 使用者上傳文件 | NFS、CephFS、物件儲存等 |
| PostgreSQL | 適合資料庫的持久化區塊儲存 |
| Vector DB | 適合其工作負載的持久化儲存 |
| Backup | 獨立備份儲存、物件儲存等 |

以上只是架構方向。

實際方案需要考慮 GPU Server 數量、 資料量、IOPS、延遲、網路及高可用需求。

<a id="s16"></a>

## 額外問題 6：StorageClass 是自己寫 YAML 還是有預設？

**Q：**

所以 StorageClass 是自己寫的 YAML， 還是 Kubernetes 有預設？

**答案：**

兩種情況都有。

取決於 Kubernetes 安裝方式、 平台及儲存套件配置。

| Kubernetes 環境 | 是否通常已有 StorageClass |
|-----------------|----------------------------|
| Google GKE | 通常有 |
| Azure AKS | 通常有 |
| AWS EKS | 取決於安裝及配置 |
| Minikube | 通常有 |
| K3s | 通常有 |
| 自行使用 kubeadm| 通常沒有 |

假設未來自行使用實體 GPU Server 搭建 Kubernetes。

如果採用 kubeadm， 通常需要額外配置儲存系統。

### 如何查看現有 StorageClass？

```bash
kubectl get storageclass
```

**或：**

```bash
kubectl get sc
```

**假設輸出：**

```text
NAME                   PROVISIONER
local-path (default)   rancher.io/local-path
shared-nfs             nfs.csi.k8s.io
longhorn               driver.longhorn.io
```

**其中：**

(default)

代表預設 StorageClass。

### StorageClass 可以自己寫嗎？

可以。

**以下為假設已安裝 Longhorn 的範例：**

```yaml
apiVersion: storage.k8s.io/v1
kind: StorageClass
metadata:
  name: fast-storage
provisioner: driver.longhorn.io
reclaimPolicy: Retain
volumeBindingMode: Immediate
```

這份 YAML 只是在定義配置方案。

必須已經存在對應的 Longhorn 儲存系統及驅動， 才能進行動態配置。

安裝儲存套件時， 也可能自動幫你建立 StorageClass。

因此不一定每次都要自己撰寫。

### Provisioner 是什麼？

```text
StorageClass = 餐廳菜單
```

```text
Provisioner = 負責做菜的廚師
```

```text
實際
Storage = 食材
```

```text
PVC = 客人的點餐單
```

```text
PV = 做好並分配給客人的餐點
```

只有菜單而沒有廚師及食材， 不會自動產生餐點。

**同樣地：**

只有 StorageClass， 沒有實際儲存及對應 Provisioner， 也不會自動取得 PV。

### PVC 一定要設定 storageClassName 嗎？

情況一：明確指定 StorageClass。

```yaml
spec:
  storageClassName: fast-storage
```

代表使用 fast-storage。

情況二：省略 storageClassName。

```yaml
spec:
  accessModes:
    - ReadWriteOnce
  resources:
    requests:
      storage: 20Gi
```

如果 Cluster 有預設 StorageClass， 通常就會使用預設 StorageClass。

如果沒有預設 StorageClass， 也沒有符合條件的 PV， PVC 可能維持 Pending。

情況三：明確不使用 StorageClass。

```yaml
spec:
  storageClassName: ""
```

通常用於綁定未指定 StorageClass 的既有 PV。

**比較：**

| 寫法 | 意義 |
|--------------------------------|------------------|
| storageClassName: fast-storage | 指定儲存方案 |
| 省略 storageClassName | 使用預設方案等 |
| storageClassName: "" | 明確不使用類別 |

### volumeBindingMode 是什麼？

**Immediate：**

PVC 建立後， 即可開始進行儲存配置或綁定。

**WaitForFirstConsumer：**

等到有 Pod 要使用該 PVC 時， 再配合 Pod 的排程位置決定儲存配置或綁定。

這對於 Local Storage 或具有拓撲限制的儲存 尤其重要。

### 完整 Dynamic Provisioning 流程

```text
GPU Server 的 SSD / HDD
    ↓
安裝儲存系統
    ↓
安裝對應 Provisioner / CSI Driver
    ↓
建立 StorageClass
    ↓
建立 PVC
    ↓
Provisioner 配置底層儲存
    ↓
建立 PV
    ↓
PVC 與 PV Bound
    ↓
Pod 使用儲存
```

**重要：**

fast-storage 是本題假設的名稱， 不是 Kubernetes 原生內建的 StorageClass。

<a id="s17"></a>

## 額外問題 7：D-1 的 port 與 targetPort 分別指誰？

**D-1：**

```yaml
apiVersion: v1
kind: Service
metadata:
  name: postgres-headless
  namespace: rag
spec:
  clusterIP: None
  selector:
    app: postgres
  ports:
    - port: 5432
      targetPort: 5432
```

**port：**

Service 宣告的服務 Port。

**targetPort：**

後端 Pod 的目標 Port。

**containerPort：**

Container 宣告使用的 Port。

**PostgreSQL 實際監聽的預設 TCP Port：**

5432

### 一般 ClusterIP Service

```text
FastAPI
    ↓
postgres-service:5432
    ↓
ClusterIP
    ↓
Kubernetes 網路轉發機制
    ↓
PostgreSQL Pod:5432
```

一般 Service 可以配置不同 Port。

**例如：**

```yaml
port: 80 targetPort: 5432
```

呼叫 Service 的 80 Port， 可以經 Service 網路機制轉發至後端 5432。

### Headless Service

```text
FastAPI
    ↓
查詢 postgres-headless 的 DNS
    ↓
取得 PostgreSQL Pod IP
    ↓
直接連線 Pod IP:5432
```

Headless Service 不具有虛擬 ClusterIP。

也不具有一般 ClusterIP Service 的 Port 轉發機制。

**例如：**

```yaml
ports:
  - port: 80
    targetPort: 5432
```

**不能期待：**

postgres-headless:80

會自動轉發至 PostgreSQL Pod 的 5432。

因為一般 DNS A Record 只會回傳 Pod IP。

呼叫端若指定 Port 80， 實際上會嘗試連接 Pod 的 80 Port。

**所以本題將 port 和 targetPort 都設定為：**

5432

### StatefulSet 的穩定 DNS

**假設：**

StatefulSet：postgres

Headless Service：postgres-headless

Namespace：rag

**Pod 名稱：**

postgres-0

**完整 DNS 名稱：**

postgres-0.postgres-headless.rag.svc.cluster.local

假設 Cluster Domain 為 cluster.local， 且相關 DNS 記錄發布條件已滿足。

即使 Pod 被重建後 IP 改變， 仍可以透過固定的 DNS 名稱找到它。

<a id="s18"></a>

## 額外問題 8：D-2 算是在使用 PVC 嗎？

**Q：**

StatefulSet 裡面沒有獨立的 PVC YAML。

這樣算是使用 PVC 嗎？

**答案：**

是。

StatefulSet 的 volumeClaimTemplates 會自動為各個 Pod 建立 PVC。

### Deployment 使用 PVC

**通常先自行建立 PVC：**

```yaml
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: document-pvc
  namespace: rag
spec:
  accessModes:
    - ReadWriteOnce
  resources:
    requests:
      storage: 50Gi
```

**然後 Deployment 引用既有 PVC：**

```yaml
volumes:
  - name: document-data
    persistentVolumeClaim:
      claimName: document-pvc
```

### StatefulSet 使用 PVC

**可以直接定義 PVC 模板：**

```yaml
volumeClaimTemplates:
  - metadata:
      name: postgres-data
    spec:
      accessModes:
        - ReadWriteOnce
      storageClassName: fast-storage
      resources:
        requests:
          storage: 20Gi
```

**Container 只需要：**

```yaml
volumeMounts:
  - name: postgres-data
    mountPath: /var/lib/postgresql/data
```

**StatefulSet 會建立：**

**Pod：**

postgres-0

**PVC：**

postgres-data-postgres-0

**如果 replicas: 3：**

```text
postgres-0
    ↓
postgres-data-postgres-0
    ↓
PV 0：20Gi
```

```text
postgres-1
    ↓
postgres-data-postgres-1
    ↓
PV 1：20Gi
```

```text
postgres-2
    ↓
postgres-data-postgres-2
    ↓
PV 2：20Gi
```

**總申請容量：**

20Gi × 3 = 60Gi

假設從空白環境開始部署， 且各個 PVC 都成功完成動態配置。

**注意：**

volumeClaimTemplates 不代表只建立一個 PVC， 然後所有 Pod 一起共用。

它會為每個 Pod 建立各自對應的 PVC。

如果 replicas 從 3 縮減至 1， 預設通常會保留原本 PVC。

實際行為也可以受到 StatefulSet PVC Retention Policy 設定影響。

<a id="s19"></a>

## 額外問題 9：PostgreSQL 不會自動同步，那如何解決？

**Q：**

如果 StatefulSet replicas 從 1 增加到 3， PostgreSQL 不會自動同步。

那解決方式是什麼？

**答案：**

需要額外使用 PostgreSQL Replication， 或者 PostgreSQL Operator。

### 先理解 FastAPI 為什麼可以增加 replicas

```text
FastAPI Service
    ├── FastAPI Pod 1
    ├── FastAPI Pod 2
    └── FastAPI Pod 3
             ↓
      共用 PostgreSQL
```

假設 FastAPI 是無狀態應用程式。

真正需要長期保留的資料都儲存在 PostgreSQL。

因此三個 FastAPI Pod 可以共用同一個資料庫。

**例如：**

FastAPI Pod 1 寫入一筆聊天紀錄。

FastAPI Pod 2 之後查詢該紀錄。

因為使用同一個資料庫， 所以可以查到相同資料。

### 只有 StatefulSet 的 PostgreSQL

**StatefulSet：**

```yaml
replicas: 3
```

**結果：**

```text
postgres-0
    ↓
PVC 0
    ↓
資料庫 0：10,000 筆
```

```text
postgres-1
    ↓
PVC 1
    ↓
資料庫 1：0 筆
```

```text
postgres-2
    ↓
PVC 2
    ↓
資料庫 2：0 筆
```

假設原本只有 postgres-0 有資料， 其他兩個使用全新 PVC。

**如果對 postgres-0 新增資料：**

postgres-0：10,001 筆

postgres-1：0 筆

postgres-2：0 筆

**原因：**

Kubernetes 只負責管理 Pod。

**它不知道：**

- PostgreSQL 資料表的意義。
- 哪個資料庫是 Primary。
- 哪個資料庫是 Standby。
- 哪些資料需要同步。
- 如何處理資料庫故障切換。

```bash
kubectl rollout restart 也不能解決資料同步問題。
```

它只會觸發 Pod 重新部署。

### 解決方式一：PostgreSQL Streaming Replication

PostgreSQL 可以配置資料複寫。

**架構：**

```text
FastAPI
    ↓
Primary PostgreSQL
    │
    ├── WAL Replication → Standby 1
    │
    └── WAL Replication → Standby 2
```

**Primary：**

主資料庫，負責讀取及寫入。

**Standby：**

備援資料庫，接收 Primary 的資料變更。

可以視設定提供唯讀查詢。

**WAL：**

Write-Ahead Log。

可以先理解成一本記錄資料變更的紀錄簿。

**例如：**

```text
Primary 新增 100 筆資料
    ↓
產生 WAL
    ↓
Standby 接收 WAL
    ↓
Standby 重播資料變更
    ↓
資料逐步同步
```

**假設複寫已追上：**

postgres-0：10,100 筆

postgres-1：10,100 筆

postgres-2：10,100 筆

**注意：**

Streaming Replication 預設採非同步複寫。

因此 Standby 可能有資料延遲。

不是每一個寫入瞬間， 三個資料庫的內容都一定完全相同。

故障切換時也可能發生部分資料遺失。

### 解決方式二：PostgreSQL Operator

可以使用專門管理 PostgreSQL 的 Kubernetes Operator。

**例如：**

- CloudNativePG
- Crunchy Postgres Operator

Operator 就像專門管理 PostgreSQL 的管理員。

**可以協助管理：**

- 建立資料庫實例。
- Primary 與 Standby 角色。
- 資料複寫。
- 故障偵測。
- Failover。
- 資料庫版本更新。
- 備份及復原整合。

**CloudNativePG 概念 YAML：**

```yaml
apiVersion: postgresql.cnpg.io/v1
kind: Cluster
metadata:
  name: rag-postgres
  namespace: rag
spec:
  instances: 3
  storage:
    size: 20Gi
    storageClass: fast-storage
```

**注意：**

這是 Operator 提供的自訂資源。

不是 Kubernetes 原生的 StatefulSet。

**必須先安裝：**

- PostgreSQL Operator。
- 對應 CRD。
- 可用的 StorageClass。
- 必要的儲存及網路環境。

Operator 也不是保證所有資料庫問題 都會自動解決。

正式環境仍需要備份、 故障測試及容量規劃。

### 資料庫 Service 應該怎麼設計？

如果 PostgreSQL 已配置 Primary 與 Standby， 通常需要依照資料庫角色區分存取入口。

**例如：**

```text
FastAPI 寫入資料
    ↓
Read-Write
Service
    ↓
Primary PostgreSQL
```

```text
FastAPI 查詢允許延遲的資料
    ↓
Read-Only
Service
    ↓
Standby PostgreSQL
```

CloudNativePG 等 Operator 可以管理 不同用途的資料庫 Service。

不能只是建立一個普通 Service， 把所有 Primary 與 Standby 混在一起， 就認為所有讀寫請求都會正常。

### 可以讓三個 PostgreSQL 使用同一個 PVC 嗎？

不應該讓三個獨立 PostgreSQL 實例， 同時讀寫同一份 PostgreSQL 資料目錄。

**錯誤架構：**

PostgreSQL 0 ──┐ PostgreSQL 1 ──┼── 同一份資料目錄 PostgreSQL 2 ──┘

**即使儲存支援：**

ReadWriteMany

也不代表 PostgreSQL 可以安全共用資料目錄。

**可能造成：**

- 資料損毀。
- 檔案鎖定問題。
- 啟動失敗。
- 資料庫狀態不一致。

**正確的複寫架構之一：**

```text
Primary PostgreSQL
    ↓
PVC 0
```

```text
Standby PostgreSQL 1
    ↓
PVC 1
```

```text
Standby PostgreSQL 2
    ↓
PVC 2
```

資料庫之間透過 PostgreSQL Replication 同步資料變更，而不是共同寫入同一個目錄。

### 目前學習階段的建議

**先學會：**

```text
單一 PostgreSQL StatefulSet
    ↓
PVC
    ↓
PV
    ↓
持久化資料   replicas: 1
```

並學習備份與復原。

**後續再學習：**

- PostgreSQL Replication
- PostgreSQL Operator
- Primary / Standby
- Failover
- High Availability
- Backup / Restore

**核心觀念：**

Kubernetes replicas： 增加應用程式執行個體。

PostgreSQL Replication： 複寫資料庫資料。

兩者是不同功能。

<a id="s20"></a>

## 額外問題 10：ConfigMap Volume 更新後需要重啟嗎？

**假設原本 ConfigMap：**

```yaml
data:
  LOG_LEVEL: "INFO"
```

**修改為：**

```yaml
data:
  LOG_LEVEL: "DEBUG"
```

**如果使用 envFrom：**

既有 Container 的環境變數仍然是 INFO。

需要重新啟動 Container 或重新建立 Pod， 才能取得新設定。

**如果使用一般 Volume：**

掛載的檔案內容通常會在一段時間後更新。

**原本：**

```text
/etc/config/LOG_LEVEL
```

**內容：**

INFO

**更新後：**

```text
/etc/config/LOG_LEVEL
```

**內容：**

DEBUG

但是 Python 程式仍然需要重新讀取檔案。

**如果 Python 只在啟動時讀取：**

```python
with open("/etc/config/LOG_LEVEL") as f:
    log_level = f.read()
```

即使檔案之後更新， 程式原本的 log_level 變數也不會自動更新。

**需要另外提供：**

- Hot Reload。
- 檔案變化監控。
- 定期重新讀取設定檔。
- 重新啟動應用程式。

**注意：**

使用 subPath 掛載 ConfigMap 或 Secret 的個別檔案時， 不會自動取得後續的內容更新。

<a id="s21"></a>

## 六、ConfigMap、Secret、PVC 的引用語法整理

### 1. envFrom

```yaml
envFrom:
  - configMapRef:
      name: rag-config
  - secretRef:
      name: rag-secret
```

### 2. env

```yaml
env:
  - name: DB_HOST
    valueFrom:
      configMapKeyRef:
        name: rag-config
        key: DB_HOST
  - name: DB_PASSWORD
    valueFrom:
      secretKeyRef:
        name: rag-secret
        key: DB_PASSWORD
```

### 3. ConfigMap Volume

```yaml
volumes:
  - name: app-config
    configMap:
      name: rag-config
```

### 4. Secret Volume

```yaml
volumes:
  - name: app-secret
    secret:
      secretName: rag-secret
```

### 5. PVC Volume

```yaml
volumes:
  - name: database-data
    persistentVolumeClaim:
      claimName: database-pvc
```

### 6. StatefulSet PVC Template

```yaml
volumeClaimTemplates:
  - metadata:
      name: database-data
    spec:
      accessModes:
        - ReadWriteOnce
      resources:
        requests:
          storage: 20Gi
```

### 7. 常見引用欄位比較

| 使用情境 | 引用欄位 |
|----------------|---------------------------------|
| ConfigMap env | configMapKeyRef.name |
| Secret env | secretKeyRef.name |
| ConfigMap 全部 | configMapRef.name |
| Secret 全部 | secretRef.name |
| ConfigMap 檔案 | configMap.name |
| Secret 檔案 | secret.secretName |
| PVC | persistentVolumeClaim.claimName |

**注意：**

ConfigMap、Secret 及 PVC 的引用方式 不能直接互相替換。

必須符合 Kubernetes API Schema。

<a id="s22"></a>

## 七、本題曾經犯過的錯誤

### 錯誤 1：Container 資料會跟著 Pod 跨 Node 移動

**原本認為：**

Container 可寫入層跨 Node 後會保留資料。

emptyDir 跨 Node 後會保留資料。

**正確：**

兩者都不會自動搬移資料。

Pod 被替換到其他 Node， 通常會使用新的 Container 及 emptyDir。

### 錯誤 2：將 Secret Volume 寫成 ConfigMap

**錯誤：**

```yaml
volumes:
  - name: app-secret
    configMap:
      name: rag-secret
```

**正確：**

```yaml
volumes:
  - name: app-secret
    secret:
      secretName: rag-secret
```

### 錯誤 3：檔案路徑只寫 mountPath

**原本回答：**

**LOG_LEVEL：**

```text
/etc/config
```

**DB_PASSWORD：**

```text
/etc/secrets
```

**正確：**

```text
/etc/config/LOG_LEVEL
```

```text
/etc/secrets/DB_PASSWORD
```

因為 mountPath 是資料夾。

Key 才是預設的檔案名稱。

### 錯誤 4：StatefulSet Volume 名稱不一致

**錯誤：**

```yaml
volumeMounts:
  - name: web-data
    mountPath: /var/lib/postgresql/data
  volumeClaimTemplates:
  - metadata:
      name: postgres-data
```

兩者名稱不同。

**正確：**

```yaml
volumeMounts:
  - name: postgres-data
    mountPath: /var/lib/postgresql/data
  volumeClaimTemplates:
  - metadata:
      name: postgres-data
```

### 錯誤 5：題目要求 env，卻使用 Secret Volume

**原本使用 Secret Volume：**

```yaml
volumeMounts:
  - name: app-secret
    mountPath: /etc/secrets
```

**但是 PostgreSQL 不會因此自動取得：**

POSTGRES_USER

POSTGRES_PASSWORD

**正確：**

```yaml
env:
  - name: POSTGRES_USER
    valueFrom:
      secretKeyRef:
        name: rag-secret
        key: DB_USERNAME
  - name: POSTGRES_PASSWORD
    valueFrom:
      secretKeyRef:
        name: rag-secret
        key: DB_PASSWORD
```

**補充：**

PostgreSQL 官方 Image 也支援某些 以 _FILE 結尾的環境變數來讀取指定檔案。

但仍然需要明確配置， 不是只掛載 Secret 就會自動讀取。

### 錯誤 6：認為 rollout restart 能解決資料庫同步

**錯誤：**

增加 PostgreSQL replicas 後， 執行 kubectl rollout restart 就能同步資料。

**正確：**

需要 PostgreSQL Replication 或 Operator。

rollout restart 只負責重新部署 Pod， 不負責資料同步。

### 錯誤 7：PVC Pending 時修改 Image

**錯誤：**

PVC Pending 可以透過修改 Container Image 解決。

**正確：**

**需要處理：**

- StorageClass。
- Provisioner。
- PV。
- PVC 綁定條件。
- 底層儲存資源。

修改 Image 無法解決儲存配置問題。

### 錯誤 8：kubectl Namespace 使用錯誤

**PV：**

```bash
kubectl get pv
```

不需要 -n rag。

**StorageClass：**

```bash
kubectl get storageclass
```

不需要 -n rag。

**PVC：**

```bash
kubectl get pvc -n rag
```

**StatefulSet：**

```bash
kubectl get statefulset -n rag
```

**原因：**

PV 與 StorageClass 屬於 Cluster 層級。

PVC 與 StatefulSet 屬於 Namespace 層級。

如果目前 Context 預設 Namespace 已設為 rag， 才可以在該情境省略 -n rag。

<a id="s23"></a>

## 八、Kubernetes Resource 與 Namespace

| Resource | 是否屬於 Namespace |
|-----------------------|--------------------|
| Pod | 是 |
| Deployment | 是 |
| ReplicaSet | 是 |
| StatefulSet | 是 |
| Service | 是 |
| ConfigMap | 是 |
| Secret | 是 |
| PersistentVolumeClaim | 是 |
| PersistentVolume | 否 |
| StorageClass | 否 |
| Node | 否 |
| Namespace | 否 |

**查看 Cluster 層級資源：**

```bash
kubectl get pv
kubectl get sc
kubectl get nodes
kubectl get namespaces
```

**查看 Namespace 層級資源：**

```bash
kubectl get pods -n rag
kubectl get deployment -n rag
kubectl get sts -n rag
kubectl get pvc -n rag
```

**查看所有 Namespace 的 PVC：**

```bash
kubectl get pvc -A
```

<a id="s24"></a>

## 九、完整 kubectl 指令整理

```bash
# 查看所有 PV
kubectl get pv

# 查看 PV 詳細資訊
kubectl describe pv demo-pv

# 查看 PV 完整 YAML
kubectl get pv demo-pv -o yaml

# 查看 rag Namespace 的 PVC
kubectl get pvc -n rag

# 查看所有 Namespace 的 PVC
kubectl get pvc -A

# 查看 PVC 詳細資訊
kubectl describe pvc document-pvc -n rag

# 查看 PVC 完整 YAML
kubectl get pvc document-pvc -n rag -o yaml

# 查看所有 StorageClass
kubectl get storageclass

# 簡寫
kubectl get sc

# 查看 StorageClass 詳細資訊
kubectl describe sc fast-storage

# 查看 StorageClass 完整 YAML
kubectl get sc fast-storage -o yaml

# 查看 StatefulSet
kubectl get statefulset -n rag

# 簡寫
kubectl get sts -n rag

# 查看 StatefulSet 詳細資訊
kubectl describe sts postgres -n rag

# 查看 StatefulSet 完整 YAML
kubectl get sts postgres -n rag -o yaml

# 查看 Pod 與所在 Node
kubectl get pods -n rag -o wide

# 持續觀察 Pod
kubectl get pods -n rag -w

# 查看 PostgreSQL Pod 詳細資訊
kubectl describe pod postgres-0 -n rag

# 查看 PostgreSQL Log
kubectl logs postgres-0 -n rag

# 查看 PVC Pending 原因
kubectl describe pvc postgres-data-postgres-0 -n rag

# 查看 Namespace Events
kubectl get events -n rag

# 查看 Headless Service
kubectl get svc postgres-headless -n rag

# 查看 Headless Service EndpointSlice
kubectl get endpointslices -n rag -l kubernetes.io/service-name=postgres-headless

# 進入測試 Worker Container
kubectl exec -it document-worker -n rag -- sh

# 查看 ConfigMap 掛載後的檔案
kubectl exec config-worker -n rag -- ls /etc/config

# 查看 LOG_LEVEL 設定檔
kubectl exec config-worker -n rag -- cat /etc/config/LOG_LEVEL

# 查看 PostgreSQL 資料目錄
kubectl exec postgres-0 -n rag -- ls /var/lib/postgresql/data

# 重新部署 StatefulSet 所管理的 Pod
kubectl rollout restart statefulset/postgres -n rag

# 查看 StatefulSet Rollout 狀態
kubectl rollout status statefulset/postgres -n rag

# 刪除測試 PostgreSQL Pod，驗證重建
kubectl delete pod postgres-0 -n rag

# 從本機暫時連線 PostgreSQL
kubectl port-forward -n rag pod/postgres-0 15432:5432
```

**使用 PostgreSQL Client 連線時：**

Host：127.0.0.1  
Port：15432

**注意：**

正式環境不要隨意執行刪除 Pod、 刪除 PVC 或重新部署資料庫等操作。

也應避免將 Secret 的內容直接輸出到 Log。

<a id="s25"></a>

## 十、實際資料持久化測試流程

未來建立測試 Cluster 後，可以執行以下驗證。

測試一：emptyDir

1. 建立 document-worker Pod。

```bash
kubectl apply -f worker.yaml
```

2. 進入 Container。

```bash
kubectl exec -it document-worker -n rag -- sh
```

3. 建立測試檔案。

```bash
echo "hello" > /app/temp/test.txt
```

4. 確認檔案。

```bash
cat /app/temp/test.txt
```

5. 離開 Container。

```bash
exit
```

6. 刪除 Pod。

```bash
kubectl delete pod document-worker -n rag
```

7. 重新建立 Pod。

```bash
kubectl apply -f worker.yaml
```

8. 查看暫存資料。

```bash
kubectl exec document-worker -n rag -- ls /app/temp
```

**預期：**

原本 test.txt 不存在。

### 測試二：PostgreSQL StatefulSet + PVC

1. 確認 StorageClass 可用。

```bash
kubectl get sc
```

2. 建立 Secret。

```bash
kubectl apply -f secret.yaml
```

3. 建立 Headless Service。

```bash
kubectl apply -f postgres-service.yaml
```

4. 建立 StatefulSet。

```bash
kubectl apply -f postgres-statefulset.yaml
```

5. 確認 PVC。

```bash
kubectl get pvc -n rag
```

**預期：**

postgres-data-postgres-0

Bound

6. 確認 Pod。

```bash
kubectl get pods -n rag
```

**預期：**

postgres-0

1/1

Running

7. 進入 PostgreSQL。

```bash
kubectl exec -it postgres-0 -n rag -- psql -U rag_user -d ragdb
```

8. 建立測試資料表。

```sql
CREATE TABLE storage_test (
    id INTEGER PRIMARY KEY,
    message TEXT
);
```

9. 寫入測試資料。

```sql
INSERT INTO storage_test (id, message)
VALUES (1, 'Kubernetes persistent storage');
```

10. 確認資料。

```sql
SELECT * FROM storage_test;
```

11. 離開 PostgreSQL。

```sql
\q
```

12. 刪除測試 Pod。

```bash
kubectl delete pod postgres-0 -n rag
```

13. 等待 StatefulSet 重建。

```bash
kubectl rollout status sts/postgres -n rag
kubectl get pods -n rag
kubectl get pvc -n rag
```

14. 重新連線 PostgreSQL。

```bash
kubectl exec -it postgres-0 -n rag -- psql -U rag_user -d ragdb
```

15. 查詢資料。

```sql
SELECT * FROM storage_test;
```

**預期：**

原本資料仍然存在。

**測試前提：**

- 只在測試環境執行。
- PostgreSQL 已成功初始化。
- 資料已完成寫入。
- PVC 保持原本的綁定關係。
- 底層儲存正常且可以重新掛載。
- StatefulSet 成功建立替代 Pod。

目前尚未進行上述實際部署測試。

此處是未來實作時的驗證流程。

<a id="s26"></a>

## 十一、本題核心觀念總整理

1. Volume 提供 Container 使用的資料來源。
2. VolumeMount 定義 Container 如何掛載 Volume。
3. mountPath 是 Container 內部的掛載位置。
4. volumeMounts.name 必須對應 Volume 名稱。
5. volumeMounts 屬於 Container。
6. volumes 屬於 Pod。
7. emptyDir 是 Pod 的臨時儲存空間。
8. Container 重啟時，emptyDir 資料保留。
9. Pod 被刪除後，emptyDir 資料不會保留。
10. hostPath 使用 Worker Node 的實際路徑。
11. hostPath 不會自動跨 Node 同步資料。
12. ConfigMap Volume 將一般設定提供為檔案。
13. Secret Volume 將敏感設定提供為檔案。
14. ConfigMap 或 Secret 的 Key 預設為檔名。
15. ConfigMap 或 Secret 的 Value 為檔案內容。
16. envFrom 注入的是環境變數。
17. Volume 掛載的是檔案。
18. Python 可以透過 os.getenv() 讀取環境變數。
19. Python 可以透過 open() 讀取檔案。
20. YAML 的 "|" 代表多行字串並保留換行。
21. command: ["sleep", "3600"] 可以讓測試 Container 暫時保持執行。
22. PVC 是持久化儲存的申請資源。
23. PV 是代表持久化儲存的 Kubernetes 資源。
24. StorageClass 定義儲存配置方式。
25. Provisioner 負責配置實際儲存及 PV。
26. Pod 通常透過 PVC 使用 PV。
27. PVC 與 PV 可以依條件自動綁定。
28. PVC 也可以透過 volumeName 指定 PV。
29. Static Provisioning 需要預先提供 PV。
30. Dynamic Provisioning 可以自動配置 PV。
31. StorageClass 沒有固定的內建名稱清單。
32. StorageClass 可以自行建立。
33. 安裝儲存系統時也可能自動建立 StorageClass。
34. 自行使用 kubeadm 搭建的 Cluster 不一定存在預設 StorageClass。
35. 省略 storageClassName 時， 如果存在預設 StorageClass，通常會使用它。
36. storageClassName: "" 代表明確不使用儲存類別。
37. ReadWriteOnce 的 Once 指的是 Node。
38. ReadWriteMany 不代表所有應用程式 都能安全共用同一份資料。
39. PV 與 StorageClass 是 Cluster 層級資源。
40. PVC 是 Namespace 層級資源。
41. 使用 PVC 不代表資料永遠不會遺失。
42. PVC 不能取代 Backup 與 Restore。
43. Deployment 可以使用 PVC。
44. StatefulSet 也可以使用 PVC。
45. StatefulSet 具有穩定的 Pod 序號與身分。
46. volumeClaimTemplates 可以自動為各 Pod 建立 PVC。
47. volumeClaimTemplates 與 template 位於相同層級。
48. StatefulSet 的 VolumeMount 名稱必須對應 volumeClaimTemplates 名稱。
49. StatefulSet Pod 重建後可以使用原本的 PVC。
50. StatefulSet 搭配 Headless Service 可以提供穩定的 Pod DNS 名稱。
51. Headless Service 不具有虛擬 ClusterIP。
52. Headless Service 不會執行一般 Service 的 Port 轉發。
53. StatefulSet replicas 增加， 不代表資料庫資料會自動同步。
54. PostgreSQL Replication 負責資料複寫。
55. PostgreSQL Operator 可以協助管理資料庫叢集。
56. kubectl rollout restart 不會讓資料庫自動同步。
57. 多個 PostgreSQL 實例不應直接共用同一個資料目錄。
58. PVC Pending 應先排查儲存配置。
59. 修改 Container Image 無法解決 PVC 綁定問題。
60. 持久化儲存、資料複寫、高可用及備份， 是不同層面的功能。

<a id="s27"></a>

## 十二、最簡單的生活化記憶表

| 元件 | 小學生版理解 |
|-----------------------|--------------------|
| Container | 教室 |
| 應用程式 | 教室裡的學生 |
| Volume | 置物櫃 |
| VolumeMount | 使用置物櫃的位置 |
| emptyDir | 臨時置物櫃 |
| hostPath | 固定教室的置物櫃 |
| ConfigMap Volume | 設定說明書 |
| Secret Volume | 敏感資料文件袋 |
| PVC | 倉庫租用申請單 |
| PV | 分配到的倉庫資源 |
| StorageClass | 倉庫的配置方案 |
| Provisioner | 分配倉庫的管理員 |
| 實際 Storage | 真正的倉庫 |
| StatefulSet | 管理固定學號的老師 |
| volumeClaimTemplates | 自動產生申請單的模板 |
| Headless Service | 學生位置的電話簿 |
| Replication | 複製資料內容 |
| Operator | 專業自動化管理員 |
| Backup | 額外保存資料副本 |

<a id="s28"></a>

## 十三、目前 RAG 系統中的元件整合

```text
公司使用者
    ↓
Ingress / Gateway
    ↓
Frontend
Service
    ↓
Frontend Deployment
    ↓
FastAPI
Service
    ↓
FastAPI Deployment
    │
    ├── ConfigMap
    │   └── 一般設定
    │
    ├── Secret
    │   └── 敏感設定
    │
    ├── Embedding Service
    │       ↓
    │   Embedding Deployment
    │
    ├── vLLM Service
    │       ↓
    │   vLLM GPU Pods
    │
    ├── Document Service
    │       ↓
    │   Document Deployment
    │       ↓
    │   PVC / PV
    │       ↓
    │   文件儲存
    │
    ├── Vector DB Service
    │       ↓
    │   Vector DB StatefulSet
    │       ↓
    │   PVC / PV
    │       ↓
    │   Vector DB 儲存
    │
    └── PostgreSQL Service
            ↓
        PostgreSQL StatefulSet
            ↓
        PVC / PV
            ↓
        PostgreSQL 儲存
```

**額外 Worker：**

```text
Document Worker
    ↓
emptyDir
    ↓
PDF 暫存、Chunking 等中間處理
```

**注意：**

以上是邏輯架構示意， 不是每次請求都會經過所有元件。

ConfigMap、Secret、PVC、PV 屬於設定及儲存關係， 不是 HTTP 流量轉發路徑。

正式資料庫叢集仍需要額外的複寫及高可用設計。

<a id="s29"></a>

## 十四、目前已學會的 Kubernetes 元件分工

| 元件 | 主要責任 |
|---------------------------|--------------------------|
| Pod | 執行應用程式 |
| Deployment | 一般應用程式部署與更新 |
| ReplicaSet | 維持 Pod 數量 |
| Scheduler | 決定 Pod 部署位置 |
| Kubelet | 管理 Node 上的 Pod |
| Service | 提供穩定服務入口 |
| EndpointSlice | 記錄 Service 後端資訊 |
| CoreDNS | 名稱解析 |
| ConfigMap | 一般設定管理 |
| Secret | 敏感設定管理 |
| Volume | 資料來源 |
| VolumeMount | Container 掛載位置 |
| PersistentVolumeClaim | 申請持久化儲存 |
| PersistentVolume | 代表持久化儲存 |
| StorageClass | 儲存配置方案 |
| Provisioner | 配置儲存及 PV |
| StatefulSet | 穩定 Pod 身分與儲存關係 |
| volumeClaimTemplates | 自動建立各 Pod 的 PVC |
| PostgreSQL Replication | 資料庫資料複寫 |
| PostgreSQL Operator | 資料庫叢集自動化管理 |

<a id="s30"></a>

## 十五、最終評分

| 考核項目 | 滿分 | 最終得分 |
|----------------------------------|------|----------|
| A. Storage 觀念與情境判斷 | 20 | 20 |
| B. Volume 與 VolumeMount YAML | 20 | 20 |
| C. PVC 與 Deployment 整合 | 20 | 20 |
| D. PostgreSQL StatefulSet | 30 | 30 |
| E. 故障排查與 kubectl | 10 | 10 |
| 總分 | 100 | 100 |

第一次得分：81 分

第二次得分：98 分

第三次得分：100 分

**最終結果：**

已通過。

不需要補考。

目前為觀念、手寫 YAML 與 kubectl 指令驗收。

尚未進行實際 Kubernetes Cluster、 CSI Driver、StorageClass、PostgreSQL 及資料持久化部署測試。

<a id="s31"></a>

## 十六、課程進度

第一階段：基礎元件理解

10 / 10 題，已完成。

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
| 8 | Job、CronJob、DaemonSet | 下一題 |
| 9 | Probe 與部署更新機制 | 尚未完成 |
| 10 | 完整 FastAPI 部署實戰 | 尚未完成 |

**目前第二階段進度：**

7 / 10

**完成比例：**

70%

**下一題：**

第 8 題：Job、CronJob 與 DaemonSet

**預計學習：**

- Deployment 與 Job 的差異。
- Job 的任務完成機制。
- completions。
- parallelism。
- backoffLimit。
- restartPolicy。
- CronJob 排程語法。
- 定期資料備份。
- 定期 RAG 文件更新。
- DaemonSet。
- 每個 Node 的監控程式。
- GPU Server 監控。
- Node Log 收集。
- Job、CronJob、DaemonSet YAML。
- 相關 kubectl 操作。
- 故障排查。

**教學規則：**

批改及筆記整理完成後先停止。

等我主動說「下一題」， 才開始下一個主題。
