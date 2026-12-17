# 第二階段｜第 10 題：完整 FastAPI 部署實戰

> **第一次得分：** 89 / 100　｜　**第二次得分：** 97 / 100　｜　**學習狀態：** 尚待最後兩題修正

<details>
<summary>章節目錄</summary>

- [一、本題學習目標](#s1)
- [二、本題環境設定](#s2)
- [三、完整部署架構](#s3)
- [四、Kubernetes YAML 檔案規劃](#s4)
  - [情境 A：基礎資源與設定管理（15 分）](#s5)
  - [情境 B：PostgreSQL 資料庫部署（25 分）](#s6)
  - [情境 C：FastAPI 完整部署（25 分）](#s7)
  - [額外問題 1：FastAPI 的 PDF 暫存空間如何設定？](#s8)
  - [情境 D：PostgreSQL 自動備份（15 分）](#s9)
  - [情境 E：整合觀念與故障排查（20 分）](#s10)
  - [額外問題 2：192.168.1.101:30080 是怎麼來的？](#s11)
  - [額外問題 3：FastAPI 的三種 Port 有什麼差異？](#s12)
  - [額外問題 4：為什麼不能使用 https://fastapi:8000？](#s13)
  - [額外問題 5：HTTP 與 HTTPS 的差異](#s14)
  - [額外問題 6：為什麼 DB_HOST 不是 Headless Service？](#s15)
  - [額外問題 7：StatefulSet 的 serviceName 到底做什麼？](#s16)
  - [額外問題 8：如果 PostgreSQL 有三個 Pod 呢？](#s17)
  - [額外問題 9：StatefulSet PVC 名稱怎麼來的？](#s18)
  - [額外問題 10：successfulJobsHistoryLimit 是管理什麼？](#s19)
  - [額外問題 11：EndpointSlice 是什麼？](#s20)
  - [額外問題 12：kubectl set image 如何使用？](#s21)
  - [額外問題 13：如何手動執行 Backup CronJob？](#s22)
- [五、完整部署順序](#s23)
- [六、完整資源數量統計](#s24)
- [七、完整 Resource 引用關係](#s25)
- [八、所有 YAML 欄位層級總整理](#s26)
- [九、完整 kubectl 指令總整理](#s27)
- [十、實際故障排查流程](#s28)
- [十一、本題曾經犯過的錯誤](#s29)
- [十二、本題核心觀念總整理](#s30)
- [十三、最簡單的生活化記憶表](#s31)
- [十四、最重要的名稱引用記憶方式](#s32)
- [十五、第一次與第二次評分](#s33)
- [十六、最後兩題補考](#s34)
- [十七、目前已具備的能力](#s35)
- [十八、第二階段課程進度](#s36)
- [十九、整體 Kubernetes 學習 Roadmap](#s37)

</details>

<a id="s1"></a>

## 一、本題學習目標

本題是第二階段 YAML 與 kubectl 的最後一題。

不再單獨學習新的 Kubernetes 元件， 而是整合前面九題已經學過的內容。

**需要完成：**

- Namespace。
- ConfigMap。
- Secret。
- PostgreSQL Headless Service。
- PostgreSQL ClusterIP Service。
- PostgreSQL StatefulSet。
- FastAPI Deployment。
- FastAPI NodePort Service。
- Backup PVC。
- Backup CronJob。
- 資源之間的連線關係。
- 健康檢查。
- RollingUpdate。
- PostgreSQL 持久化。
- 資料庫定期備份。
- kubectl 操作。
- 基礎故障排查。

**核心目標：**

不只是會寫每個 Kubernetes Resource 的 YAML。

**而是理解：**

1. 每個 Resource 負責什麼？
2. Resource 之間如何連接？
3. 流量從哪裡進來？
4. 流量往哪裡走？
5. 應用程式如何取得設定？
6. 資料儲存在哪裡？
7. 發生故障時應該檢查哪個元件？
8. 更新、刪除及 Rollback 會影響哪些資源？

<a id="s2"></a>

## 二、本題環境設定

假設公司已經建立一套多節點 Kubernetes Cluster。

| Node Name | Node IP | 角色 |
| --------------- | --------------- | --------------- |
| control-plane | 192.168.1.100 | Control Plane |
| worker-1 | 192.168.1.101 | Worker |
| worker-2 | 192.168.1.102 | Worker |
| worker-3 | 192.168.1.103 | Worker |

**其他環境設定：**

| 項目 | 設定 |
| --------------------- | ------------------ |
| Namespace | rag |
| StorageClass | fast-storage |
| FastAPI Image | rag-fastapi:v1 |
| PostgreSQL Image | postgres:16 |
| Backup Image | rag-backup:v1 |
| FastAPI Port | 8000 |
| PostgreSQL Port | 5432 |
| FastAPI Service Port | 80 |
| NodePort | 30080 |
| Time Zone | Asia/Taipei |

**假設：**

- Cluster 已經建立完成。
- fast-storage 已經存在。
- StorageClass 支援動態配置 PV。
- 所需 Docker Image 均已準備好。
- FastAPI 監聽 0.0.0.0:8000。
- FastAPI 已提供健康檢查 API。
- FastAPI 與 Backup 程式會讀取指定環境變數。
- 公司測試電腦可以連線至 Worker Node。
- NodePort 網路配置正常。
- 尚未配置 HTTPS 或 TLS。
- Kubernetes 版本支援本題所使用的欄位。

以上都是教學假設。

目前尚未實際建立及測試 Cluster。

<a id="s3"></a>

## 三、完整部署架構

~~~text
公司使用者
    ↓
http://192.168.1.101:30080
    ↓
FastAPI NodePort Service fastapi-service
    ↓
Service Port：80 Target Port：8000
    ↓
FastAPI Deployment
    ↓
ReplicaSet
    ├── FastAPI Pod 1
    ├── FastAPI Pod 2
    └── FastAPI Pod 3
~~~

~~~text
每個 FastAPI Pod：
     ├── ConfigMap：rag-config
    ├── Secret：rag-secret
    ├── emptyDir：temp-data
    ├── startupProbe
    ├── livenessProbe
    └── readinessProbe
~~~

~~~text
FastAPI Pod
    ↓
postgres-service:5432
    ↓
PostgreSQL ClusterIP Service
    ↓
PostgreSQL Pod：postgres-0
    ↓
PVC：postgres-data-postgres-0
    ↓
PV
    ↓
實際持久化儲存空間
~~~

**PostgreSQL Headless Service：**

~~~text
postgres-headless
    ↓
提供 StatefulSet 穩定網路身分
    ↓
postgres-0.postgres-headless.rag.svc.cluster.local
~~~

**每日資料庫備份：**

~~~text
CronJob：postgres-backup
    ↓
每天凌晨 03:00
    ↓
Backup Job
    ↓
Backup Pod
    ├── 讀取 ConfigMap
    ├── 讀取 Secret
    ├── 透過 postgres-service 連接 PostgreSQL
    └── 執行 backup.py
          ↓
        /backup
          ↓
        backup-pvc
          ↓
        PV
          ↓
        備份儲存空間
~~~

**注意：**

以上包含資源管理、設定依賴及網路連線關係。

ConfigMap、Secret、PVC、Probe、 Deployment Controller 並不是 HTTP 流量轉發元件。

<a id="s4"></a>

## 四、Kubernetes YAML 檔案規劃

~~~text
rag-project/
│ ├── app/
│   ├── main.py
│   ├── requirements.txt
│   └── Dockerfile
│ ├── backup/
│   ├── backup.py
│   └── Dockerfile
│ └── k8s/
    ├── 01-namespace.yaml
    ├── 02-configmap.yaml
    ├── 03-secret.yaml
    ├── 04-postgres-headless.yaml
    ├── 05-postgres-service.yaml
    ├── 06-postgres-statefulset.yaml
    ├── 07-fastapi-deployment.yaml
    ├── 08-fastapi-service.yaml
    ├── 09-backup-pvc.yaml
    └── 10-backup-cronjob.yaml
~~~

本題總共有 10 份需要手動撰寫的 YAML。

其他資源由 Kubernetes Controller 或 儲存配置機制自動建立。

**例如：**

- ReplicaSet。
- Pod。
- Job。
- StatefulSet 專屬 PVC。
- 動態配置的 PV。
- EndpointSlice。

實際專案可以將多份 YAML 寫在同一份檔案。

**不同 Resource 之間使用：**

~~~yaml
---
~~~

進行分隔。

**注意：**

本題使用教學用假密碼。

正式環境的 Secret 不應直接以明文提交至 Git。

<a id="s5"></a>

### 情境 A：基礎資源與設定管理（15 分）

#### A-1. Namespace（3 分）

**需求：**

Namespace Name：rag

**完整正確 YAML：**

~~~yaml
apiVersion: v1
kind: Namespace
metadata:
  name: rag
~~~

**檔案名稱：**

`01-namespace.yaml`

**用途：**

建立一個名為 rag 的 Namespace， 用來管理本題所有 Namespace 層級的資源。

**注意：**

Namespace 本身屬於 Cluster 層級資源。

因此不需要設定： metadata: namespace:

其他應用程式資源則設定： metadata: namespace: rag

本小題得分：3 / 3

#### A-2. ConfigMap（6 分）

**需求：**

| 項目 | 需求 |
| ---------------- | ------------ |
| ConfigMap Name | rag-config |
| Namespace | rag |

**Data：**

| Key | Value |
| ------------ | ------------------ |
| DB_HOST | postgres-service |
| DB_PORT | 5432 |
| DB_NAME | ragdb |
| LOG_LEVEL | INFO |
| MAX_TOKENS | 4096 |
| APP_ENV | production |

**完整正確 YAML：**

~~~yaml
apiVersion: v1
kind: ConfigMap
metadata:
  name: rag-config
  namespace: rag
data:
  DB_HOST: "postgres-service"
  DB_PORT: "5432"
  DB_NAME: "ragdb"
  LOG_LEVEL: "INFO"
  MAX_TOKENS: "4096"
  APP_ENV: "production"
~~~

**檔案名稱：**

`02-configmap.yaml`

ConfigMap 用來儲存非敏感設定。

**注意：**

ConfigMap 的 data 欄位需要字串值。

因此數字與布林值建議使用引號。

**正確：**

~~~yaml
DB_PORT: "5432"
~~~

~~~yaml
MAX_TOKENS: "4096"
~~~

**不應直接將 ConfigMap data 寫成整數：**

~~~yaml
DB_PORT: 5432
~~~

##### ConfigMap 使用關係

~~~text
rag-config
    ├── FastAPI：envFrom
    ├── PostgreSQL：configMapKeyRef
    └── Backup Pod：envFrom
~~~

**FastAPI 可以使用 Python：**

import os

db_host = os.getenv("DB_HOST") db_port = int(os.getenv("DB_PORT", "5432")) db_name = os.getenv("DB_NAME")

取得對應設定。

**注意：**

DB_PORT 雖然在 ConfigMap 是字串， Python 仍然可以自行轉換成 int。

本小題得分：6 / 6

#### A-3. Secret（6 分）

**需求：**

| 項目 | 需求 |
| ---------- | ------------ |
| Name | rag-secret |
| Namespace | rag |
| Type | Opaque |
| 注入方式 | stringData |

**資料：**

| Key | Value |
| ------------- | --------------- |
| DB_USERNAME | rag_user |
| DB_PASSWORD | demo-password |
| API_KEY | demo-api-key |

**完整正確 YAML：**

~~~yaml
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
~~~

**檔案名稱：**

`03-secret.yaml`

Secret 用於管理敏感資料。

**stringData：**

可以直接輸入原始字串。

Kubernetes 會轉換成對應的 data 表示方式。

**注意：**

Base64 不是加密。

**Secret 仍然需要適當的：**

- RBAC 權限管理。
- Encryption at Rest。
- Secret 管理流程。
- 避免明文提交 Git。

本題所有密碼皆為教學用假資料。

正式環境也應該遵守最小權限原則。

FastAPI、PostgreSQL 與 Backup 程式， 不一定需要共用同一份包含所有密碼的 Secret。

可以依不同應用程式用途拆分 Secret， 並使用不同權限的資料庫帳號。

本小題得分：6 / 6

情境 A 得分：15 / 15

<a id="s6"></a>

### 情境 B：PostgreSQL 資料庫部署（25 分）

##### 為什麼 PostgreSQL 有兩個 Service？

**本題使用：**

1. postgres-headless
2. postgres-service

**postgres-headless：**

Headless Service。

提供 StatefulSet 的穩定 Pod 網路身分。

**postgres-service：**

ClusterIP Service。

提供 FastAPI 與 Backup Pod 的資料庫存取入口。

兩個 Service 都可以選擇相同的 PostgreSQL Pod。

~~~text
postgres-headless
        │         ├── postgres-0
        │ postgres-service
~~~

這是本題採用的架構設計。

不是 Kubernetes 強制規定 PostgreSQL 一定要建立兩個 Service。

#### B-1. PostgreSQL Headless Service（5 分）

**需求：**

| 項目 | 需求 |
| -------------- | ------------------- |
| Service Name | postgres-headless |
| Namespace | rag |
| Service Type | Headless |
| Selector | app: postgres |
| Port | 5432 |
| Target Port | 5432 |

**完整正確 YAML：**

~~~yaml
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
~~~

**檔案名稱：**

`04-postgres-headless.yaml`

**Headless Service 的核心設定：**

~~~yaml
clusterIP: None
~~~

不是： type: Headless

Kubernetes 沒有 type: Headless 這種 Service Type。

也可以寫成： spec: type: ClusterIP clusterIP: None

Headless Service 不配置一般 ClusterIP 虛擬 IP。

具有 Selector 的 Headless Service， 通常透過 DNS 回傳符合條件的 Pod IP。

本小題得分：5 / 5

#### B-2. PostgreSQL ClusterIP Service（5 分）

**需求：**

| 項目 | 需求 |
| -------------- | ------------------ |
| Service Name | postgres-service |
| Namespace | rag |
| Service Type | ClusterIP |
| Selector | app: postgres |
| Port | 5432 |
| Target Port | 5432 |

**完整正確 YAML：**

~~~yaml
apiVersion: v1
kind: Service
metadata:
  name: postgres-service
  namespace: rag
spec:
  type: ClusterIP
  selector:
    app: postgres
  ports:
    - port: 5432
      targetPort: 5432
~~~

**檔案名稱：**

`05-postgres-service.yaml`

**完整連線關係：**

~~~text
FastAPI Pod
    ↓
postgres-service:5432
    ↓
ClusterIP
    ↓
符合 app: postgres 的就緒 Pod
    ↓
PostgreSQL Container:5432
~~~

ClusterIP 是預設 Service Type。

因此： type: ClusterIP

可以省略。

本題明確寫出來，讓用途更加清楚。

本小題得分：5 / 5

#### B-3. PostgreSQL StatefulSet（15 分）

**基本需求：**

| 項目 | 需求 |
| ----------------- | ------------------- |
| StatefulSet Name | postgres |
| Namespace | rag |
| serviceName | postgres-headless |
| Replicas | 1 |
| Selector | app: postgres |
| Pod Label | app: postgres |
| Container Name | postgres |
| Image | postgres:16 |
| Container Port | 5432 |

**環境變數：**

| Container Env | 來源 | Key |
| ------------------ | ------------ | ------------- |
| POSTGRES_USER | rag-secret | DB_USERNAME |
| POSTGRES_PASSWORD | rag-secret | DB_PASSWORD |
| POSTGRES_DB | rag-config | DB_NAME |

**持久化儲存：**

| 項目 | 需求 |
| --------------------------- | -------------------------- |
| Volume Claim Template Name | postgres-data |
| StorageClass | fast-storage |
| Access Mode | ReadWriteOnce |
| Storage | 20Gi |
| Mount Path | /var/lib/postgresql/data |

**readinessProbe：**

| 項目 | 需求 |
| ------------------ | ---------------- |
| 檢查方式 | exec |
| Command | pg_isready |
| Host | 127.0.0.1 |
| Port | 5432 |
| periodSeconds | 5 |
| timeoutSeconds | 2 |
| failureThreshold | 3 |

**完整正確 YAML：**

~~~yaml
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
              valueFrom:
                configMapKeyRef:
                  name: rag-config
                  key: DB_NAME
          readinessProbe:
            exec:
              command:
                - pg_isready
                - -h
                - "127.0.0.1"
                - -p
                - "5432"
            periodSeconds: 5
            timeoutSeconds: 2
            failureThreshold: 3
          volumeMounts:
            - name: postgres-data
              mountPath: /var/lib/postgresql/data
  volumeClaimTemplates:
    - metadata:
        name: postgres-data
      spec:
        storageClassName: fast-storage
        accessModes:
          - ReadWriteOnce
        resources:
          requests:
            storage: 20Gi
~~~

**檔案名稱：**

`06-postgres-statefulset.yaml`

##### 為什麼 PostgreSQL 不直接使用 envFrom？

**因為本題 Secret 的 Key：**

`DB_USERNAME`

`DB_PASSWORD`

**但是 PostgreSQL 官方 Image 使用：**

`POSTGRES_USER`

`POSTGRES_PASSWORD`

**ConfigMap 的 Key：**

`DB_NAME`

**但 PostgreSQL Image 使用：**

`POSTGRES_DB`

**如果直接使用：**

~~~yaml
envFrom:
  - secretRef:
      name: rag-secret
~~~

**Container 取得的環境變數名稱是：**

DB_USERNAME DB_PASSWORD API_KEY

**Kubernetes 不會自動將：**

`DB_USERNAME`

**改成：**

`POSTGRES_USER`

**因此需要：**

~~~yaml
env:
  - name: POSTGRES_USER
    valueFrom:
      secretKeyRef:
        name: rag-secret
        key: DB_USERNAME
~~~

**name：**

Container 最終取得的環境變數名稱。

**secretKeyRef.name：**

Secret 資源名稱。

**secretKeyRef.key：**

Secret 裡面的 Key。

configMapKeyRef 也是相同概念。

##### PostgreSQL 最終取得的環境變數

`POSTGRES_USER=rag_user`

`POSTGRES_PASSWORD=demo-password`

`POSTGRES_DB=ragdb`

**注意：**

PostgreSQL 官方 Image 的這些初始化環境變數， 主要在資料目錄尚未初始化時使用。

如果 PVC 已經具有原本的 PostgreSQL 資料，

單純修改 Secret 或 ConfigMap， 不會自動修改既有資料庫帳號、密碼及資料庫名稱。

##### PostgreSQL readinessProbe

~~~yaml
readinessProbe:
  exec:
    command: ["pg_isready", "-h", "127.0.0.1", "-p", "5432"]
  periodSeconds: 5
  timeoutSeconds: 2
  failureThreshold: 3
~~~

**代表 Kubelet 在 PostgreSQL Container 內執行：**

pg_isready -h 127.0.0.1 -p 5432

不是透過 postgres-service 檢查。

而是直接檢查 Container 所在 Pod 的 PostgreSQL。

**pg_isready：**

檢查 PostgreSQL 是否接受連線。

**Exit Code 0：**

檢查成功。

**非零 Exit Code：**

檢查失敗。

**注意：**

pg_isready 不代表所有 SQL、 資料庫權限或業務資料都一定正常。

##### PostgreSQL 持久化關係

~~~text
StatefulSet：postgres
    ↓
volumeClaimTemplates：postgres-data
    ↓
自動建立 PVC
    ↓
postgres-data-postgres-0
    ↓
StorageClass：fast-storage
    ↓
動態配置 PV
    ↓
實際儲存空間
~~~

**Container：**

~~~text
/var/lib/postgresql/data
     ↓
~~~

~~~text
volumeMounts.name：postgres-data
     ↓
~~~

~~~text
StatefulSet 自動配置的 Volume
     ↓
~~~

PVC：postgres-data-postgres-0

**注意：**

使用 volumeClaimTemplates 時， 不需要自己在 Pod spec.volumes 裡面 另外建立相同名稱的 PVC Volume。

StatefulSet Controller 會處理對應關係。

##### StatefulSet YAML 層級

~~~text
StatefulSet
    ↓
spec
    ├── serviceName
    ├── replicas
    ├── selector
    ├── template
    │     ├── metadata
    │     │     └── labels
    │     │     │     └── spec
    │           └── containers
    │                 ├── name
    │                 ├── image
    │                 ├── ports
    │                 ├── env
    │                 ├── readinessProbe
    │                 └── volumeMounts
    │     └── volumeClaimTemplates
          ├── metadata
          │     └── name
          └── spec
                ├── storageClassName
                ├── accessModes
                └── resources
                      └── requests
                            └── storage
~~~

volumeClaimTemplates 與 template 位於同一層。

不是 Container 層級。

也不是 template.spec 的欄位。

本小題得分：15 / 15

情境 B 得分：25 / 25

<a id="s7"></a>

### 情境 C：FastAPI 完整部署（25 分）

#### C-1. FastAPI Deployment（20 分）

**基本需求：**

| 項目 | 需求 |
| ----------------- | ---------------- |
| Deployment Name | fastapi |
| Namespace | rag |
| Replicas | 3 |
| Selector | app: fastapi |
| Pod Label | app: fastapi |
| Container Name | fastapi |
| Image | rag-fastapi:v1 |
| Container Port | 8000 |

**設定注入：**

| 項目 | 需求 |
| ------------ | ------------ |
| ConfigMap | rag-config |
| Secret | rag-secret |
| 注入方式 | envFrom |

**暫存空間：**

| 項目 | 需求 |
| ------------- | ----------- |
| Volume Name | temp-data |
| Volume Type | emptyDir |
| Mount Path | /app/temp |
| 掛載權限 | 可讀寫 |

**更新策略：**

| 項目 | 需求 |
| ---------------- | --------------- |
| strategy | RollingUpdate |
| maxSurge | 1 |
| maxUnavailable | 0 |

**startupProbe：**

| 項目 | 需求 |
| ------------------ | ---------- |
| 檢查方式 | httpGet |
| path | /startup |
| port | 8000 |
| periodSeconds | 5 |
| timeoutSeconds | 2 |
| failureThreshold | 24 |

**livenessProbe：**

| 項目 | 需求 |
| ------------------ | --------- |
| 檢查方式 | httpGet |
| path | /health |
| port | 8000 |
| periodSeconds | 10 |
| timeoutSeconds | 2 |
| failureThreshold | 3 |

**readinessProbe：**

| 項目 | 需求 |
| ------------------ | --------- |
| 檢查方式 | httpGet |
| path | /ready |
| port | 8000 |
| periodSeconds | 5 |
| timeoutSeconds | 2 |
| failureThreshold | 2 |
| successThreshold | 1 |

**完整正確 YAML：**

~~~yaml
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
          volumeMounts:
            - name: temp-data
              mountPath: /app/temp
              readOnly: false
      volumes:
        - name: temp-data
          emptyDir: {}
~~~

**檔案名稱：**

`07-fastapi-deployment.yaml`

##### FastAPI Deployment 完整資源關係

~~~text
Deployment：fastapi
    ↓
ReplicaSet
    ↓
三個 FastAPI Pod
~~~

**每個 Pod 都具有：**

- 一個 FastAPI Container。
- ConfigMap 環境變數。
- Secret 環境變數。
- startupProbe。
- livenessProbe。
- readinessProbe。
- 專屬 emptyDir。

##### FastAPI 取得的環境變數

`DB_HOST=postgres-service`

`DB_PORT=5432`

`DB_NAME=ragdb`

`LOG_LEVEL=INFO`

`MAX_TOKENS=4096`

`APP_ENV=production`

`DB_USERNAME=rag_user`

`DB_PASSWORD=demo-password`

`API_KEY=demo-api-key`

**envFrom：**

將 ConfigMap 或 Secret 的 Key 直接作為 Container 的環境變數名稱。

##### FastAPI 如何連接 PostgreSQL？

**Python 概念範例：**

import os

db_host = os.getenv("DB_HOST") db_port = int(os.getenv("DB_PORT")) db_name = os.getenv("DB_NAME") db_username = os.getenv("DB_USERNAME") db_password = os.getenv("DB_PASSWORD")

**取得：**

db_host = "postgres-service"

db_port = 5432

db_name = "ragdb"

接著由 PostgreSQL Client 或 Driver 建立資料庫連線。

**概念流程：**

~~~text
Python os.getenv()
    ↓
DB_HOST=postgres-service
    ↓
DNS 查詢 postgres-service
    ↓
取得 ClusterIP
    ↓
連接 5432 Port
    ↓
Service 網路機制轉發
    ↓
PostgreSQL Pod
~~~

**注意：**

ConfigMap 只是提供設定值。

Kubernetes 不會看到 DB_HOST， 就自動幫 FastAPI 建立資料庫連線。

實際連線仍需要 Python 程式實作。

##### RollingUpdate 策略

~~~yaml
replicas: 3
~~~

~~~yaml
strategy:
  type: RollingUpdate
  rollingUpdate:
    maxSurge: 1
    maxUnavailable: 0
~~~

**代表：**

平常有三個 FastAPI Pod。

**更新時的目標 Pod 上限：**

3 + 1 = 4

**正常更新策略的 Available 下限：**

3 - 0 = 3

新版本 Pod 必須符合 Available 條件， 才會逐步移除原本健康的舊版 Pod。

**注意：**

這是正常更新的控制目標。

不能保證發生 Node 故障、 應用程式異常等情況時仍然有三個可用 Pod。

##### 三種 Probe

**startupProbe：**

檢查 /startup。

**名目啟動容許時間：**

5 × 24 = 120 秒。

**livenessProbe：**

檢查 /health。

連續失敗三次後， Kubelet 終止 Container 並依重啟策略處理。

**readinessProbe：**

檢查 /ready。

連續失敗兩次後， 會影響 Pod 的就緒狀態。

readinessProbe 恢復成功一次後， 可以恢復 Container 的就緒狀態。

**本題假設 /ready 同時檢查：**

- FastAPI 是否完成初始化。
- 必要的 PostgreSQL 連線是否正常。

本小題得分：20 / 20

#### C-2. FastAPI NodePort Service（5 分）

**需求：**

| 項目 | 需求 |
| -------------- | ----------------- |
| Service Name | fastapi-service |
| Namespace | rag |
| Service Type | NodePort |
| Selector | app: fastapi |
| Port | 80 |
| Target Port | 8000 |
| NodePort | 30080 |
| Protocol | TCP |

**完整正確 YAML：**

~~~yaml
apiVersion: v1
kind: Service
metadata:
  name: fastapi-service
  namespace: rag
spec:
  type: NodePort
  selector:
    app: fastapi
  ports:
    - port: 80
      targetPort: 8000
      nodePort: 30080
      protocol: TCP
~~~

**檔案名稱：**

`08-fastapi-service.yaml`

**完整網路關係：**

~~~text
公司測試電腦
    ↓
192.168.1.101:30080
    ↓
NodePort Service
    ↓
選擇就緒的 FastAPI Pod
    ↓
Pod IP:8000
~~~

**Cluster 內部：**

~~~text
其他 Pod
    ↓
fastapi-service:80
    ↓
ClusterIP
    ↓
選擇就緒的 FastAPI Pod
    ↓
Pod IP:8000
~~~

NodePort Service 同時具備 ClusterIP 功能。

因此不需要為 FastAPI 另外建立一個 ClusterIP Service， 才能提供 Cluster 內部連線。

本小題得分：5 / 5

情境 C 得分：25 / 25

<a id="s8"></a>

### 額外問題 1：FastAPI 的 PDF 暫存空間如何設定？

**需求：**

| 項目 | 需求 |
| ------------- | ----------- |
| Volume Name | temp-data |
| Volume Type | emptyDir |
| Mount Path | /app/temp |
| 掛載權限 | 可讀寫 |

正確 YAML： spec: template: spec: containers: - name: fastapi image: rag-fastapi:v1 volumeMounts: - name: temp-data mountPath: /app/temp readOnly: false volumes: - name: temp-data emptyDir: {}

#### YAML 層級

**volumes：**

Pod 層級。

**volumeMounts：**

Container 層級。

**完整關係：**

~~~text
Container
    ↓
mountPath: /app/temp
    ↓
volumeMounts.name: temp-data
    ↓
volumes.name: temp-data
    ↓
emptyDir
~~~

#### 如果 replicas: 3 呢？

~~~text
FastAPI Pod 1
    ↓
/app/temp
    ↓
emptyDir 1
~~~

~~~text
FastAPI Pod 2
    ↓
/app/temp
    ↓
emptyDir 2
~~~

~~~text
FastAPI Pod 3
    ↓
/app/temp
    ↓
emptyDir 3
~~~

三個 FastAPI Pod 的暫存空間完全獨立。

**即使三個 Container 使用相同的路徑：**

`/app/temp`

也不代表三個 Pod 可以讀取彼此的暫存檔案。

#### 資料生命週期

| 操作 | 暫存資料是否保留 |
| ---------------------------- | ------------------ |
| 原本 Pod 的 Container 重啟 | 是 |
| Pod 被刪除 | 否 |
| Pod 被重新建立 | 否 |
| RollingUpdate 替換 Pod | 否 |
| Pod 被替換到其他 Node | 否 |
| 其他 Pod 讀取相同路徑 | 不會取得原本資料 |

如果使用者先上傳 PDF 至 Pod 1。

下一次 Request 被 Service 分配至 Pod 2。

Pod 2 不一定可以找到 Pod 1 的 PDF。

**因此 emptyDir 適合：**

- 單次 Request 的暫存資料。
- PDF 解析過程產生的暫存檔案。
- Embedding 處理過程的中間檔案。

**不適合：**

- 長期保存使用者上傳的 PDF。
- 多個 FastAPI Pod 共用文件。
- 跨 Pod 的任務資料保存。

**如果未來需要保存正式 RAG 文件， 可以考慮：**

- 支援 ReadWriteMany 的共享儲存。
- NFS。
- CephFS。
- Object Storage。
- 其他適合的持久化儲存。

這些內容會在後續 Storage 階段深入學習。

#### readOnly

~~~yaml
readOnly: false
~~~

允許掛載路徑讀寫。

readOnly 預設為 false。

所以也可以直接省略。

但是 readOnly: false 不代表一定具有寫入權限。

**仍須考慮：**

- Container 執行帳號。
- Linux 檔案權限。
- SecurityContext。
- 底層儲存設定。

<a id="s9"></a>

### 情境 D：PostgreSQL 自動備份（15 分）

#### D-1. Backup PVC（5 分）

**需求：**

| 項目 | 需求 |
| -------------- | --------------- |
| PVC Name | backup-pvc |
| Namespace | rag |
| StorageClass | fast-storage |
| Access Mode | ReadWriteOnce |
| Storage | 50Gi |

**完整正確 YAML：**

~~~yaml
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: backup-pvc
  namespace: rag
spec:
  storageClassName: fast-storage
  accessModes:
    - ReadWriteOnce
  resources:
    requests:
      storage: 50Gi
~~~

**檔案名稱：**

`09-backup-pvc.yaml`

本題已假設 fast-storage 支援動態配置。

因此不需要自己另外建立 PV YAML。

**注意：**

PostgreSQL 的 PVC 與 Backup PVC 是不同的。

**postgres-data-postgres-0：**

20Gi。

保存 PostgreSQL 正式資料。

**backup-pvc：**

50Gi。

保存 PostgreSQL 備份檔案。

本小題得分：5 / 5

#### D-2. Backup CronJob（10 分）

**排程需求：**

| 項目 | 需求 |
| ---------------------------- | ----------------- |
| CronJob Name | postgres-backup |
| Namespace | rag |
| schedule | 0 3 * * * |
| timeZone | Asia/Taipei |
| concurrencyPolicy | Forbid |
| successfulJobsHistoryLimit | 5 |
| failedJobsHistoryLimit | 2 |
| backoffLimit | 3 |
| restartPolicy | Never |

**Container：**

| 項目 | 需求 |
| ---------------- | ------------------------------ |
| Container Name | backup |
| Image | rag-backup:v1 |
| Command | ["python", "/app/backup.py"] |
| ConfigMap | rag-config |
| Secret | rag-secret |
| 注入方式 | envFrom |

**Volume：**

| 項目 | 需求 |
| ------------- | ------------- |
| Volume Name | backup-data |
| PVC | backup-pvc |
| Mount Path | /backup |
| 掛載權限 | 可讀寫 |

**完整正確 YAML：**

~~~yaml
apiVersion: batch/v1
kind: CronJob
metadata:
  name: postgres-backup
  namespace: rag
spec:
  schedule: "0 3 * * *"
  timeZone: "Asia/Taipei"
  concurrencyPolicy: Forbid
  suspend: false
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
                  readOnly: false
          volumes:
            - name: backup-data
              persistentVolumeClaim:
                claimName: backup-pvc
~~~

**檔案名稱：**

`10-backup-cronjob.yaml`

##### CronJob 完整運作流程

~~~text
每天台灣時間凌晨 03:00
    ↓
CronJob Controller
    ↓
建立 Backup Job
    ↓
Job Controller
    ↓
建立 Backup Pod
    ↓
Scheduler 選擇 Node
    ↓
Kubelet 啟動 Container
    ↓
讀取 ConfigMap 與 Secret
    ↓
掛載 backup-pvc 至 /backup
    ↓
執行 python /app/backup.py
    ↓
連接 postgres-service:5432
    ↓
執行資料庫備份
    ↓
將備份檔案寫入 /backup
    ↓
PVC / PV
    ↓
Python 成功結束
    ↓
Job Complete
~~~

##### Backup Python 程式的責任

**Kubernetes 負責：**

- 定時建立 Job。
- 建立 Pod。
- 啟動 Container。
- 注入環境變數。
- 掛載 Volume。
- 依照失敗限制進行重試。

**backup.py 負責：**

- 讀取環境變數。
- 連接 PostgreSQL。
- 執行備份工具。
- 建立備份檔案。
- 驗證備份成功。
- 管理備份檔案名稱。
- 管理備份保留政策。
- 回傳正確的 Exit Code。

**例如：**

~~~text
/backup/
├── ragdb-2026-12-14.dump
├── ragdb-2026-12-15.dump
└── ragdb-2026-12-16.dump
~~~

Kubernetes 不會自動替你實作 backup.py。

##### Backup Volume 名稱關係

~~~yaml
volumeMounts:
  - name: backup-data
    mountPath: /backup
volumes:
  - name: backup-data
    persistentVolumeClaim:
      claimName: backup-pvc
~~~

**三個名稱：**

**volumeMounts.name：**

`backup-data`

**volumes.name：**

`backup-data`

**persistentVolumeClaim.claimName：**

`backup-pvc`

前兩者必須相同。

第三者必須對應已經存在的 PVC。

##### Backup 資料保護注意事項

本題將備份資料儲存於另一個 PVC。

這可以讓備份 Pod 被刪除之後， 仍然保有備份資料。

但不代表已具有完整災難復原能力。

**例如：**

如果正式 PostgreSQL PVC 與 Backup PVC 都位於同一套故障的底層儲存，

可能同時失去正式資料及備份。

**正式環境還需要：**

- 獨立故障域的備份儲存。
- 備份保留政策。
- 備份完整性驗證。
- 定期 Restore 測試。
- 必要時使用異地備份。
- 必要時配置 PostgreSQL PITR。

本小題目前得分：8 / 10

**原因：**

第二次提交時， volumeMounts.name 與 volumes.name 不一致。

情境 D 目前得分：13 / 15

<a id="s10"></a>

### 情境 E：整合觀念與故障排查（20 分）

#### E-1. 系統運作情境（10 分）

**Q1：**

所有資源正常部署後， 不計入備份任務及更新期間的 Pod，

FastAPI 與 PostgreSQL 總共有幾個 Pod？

**答案：**

4 個。

**FastAPI：**

~~~yaml
replicas: 3
~~~

**PostgreSQL：**

~~~yaml
replicas: 1
~~~

**因此：**

3 + 1 = 4

---

**Q2：**

FastAPI Pod 要連接 PostgreSQL， 應該使用什麼 Hostname 與 Port？

**答案：**

`postgres-service:5432`

**原因：**

**ConfigMap：**

~~~yaml
DB_HOST: "postgres-service"
DB_PORT: "5432"
~~~

PostgreSQL Service： metadata: name: postgres-service spec: ports: - port: 5432 targetPort: 5432

---

**Q3：**

公司測試電腦要透過 worker-1 存取 FastAPI， 完整 HTTP URL 是什麼？

**答案：**

`http://192.168.1.101:30080`

**原因：**

**worker-1 Node IP：**

`192.168.1.101`

**FastAPI Service：**

~~~yaml
nodePort: 30080
~~~

本題 FastAPI 使用 HTTP， 尚未配置 TLS。

---

**Q4：**

Cluster 內同一個 Namespace 的其他 Pod， 要透過 FastAPI Service 存取 API，

應該使用什麼 HTTP URL？

**答案：**

`http://fastapi-service:80`

**或者：**

`http://fastapi-service`

HTTP 預設 Port 為 80，因此可以省略。

**注意：**

**不是：**

`https://fastapi-service:80`

本題沒有配置 HTTPS。

---

**Q5：**

PostgreSQL StatefulSet 自動建立的 Pod 名稱是什麼？

**答案：**

`postgres-0`

**命名規則：**

StatefulSet Name + "-" + Pod Ordinal

---

**Q6：**

PostgreSQL StatefulSet 自動建立的 PVC 名稱是什麼？

**答案：**

`postgres-data-postgres-0`

**命名規則：**

volumeClaimTemplates Name + "-" + Pod Name

**本題：**

postgres-data + "-" + postgres-0

**結果：**

`postgres-data-postgres-0`

**不是：**

`postgres-headless-postgres-0`

PVC 命名與 Headless Service 名稱無關。

---

**Q7：**

假設手動刪除 PostgreSQL Pod，

重新建立後是否會使用原本的 PVC？

**答案：**

會。

**StatefulSet 會重新建立：**

`postgres-0`

**並重新使用：**

`postgres-data-postgres-0`

**前提：**

原本 PVC 仍然存在， 底層儲存正常且能重新掛載。

---

**Q8：**

如果將 PostgreSQL StatefulSet 的 replicas 修改成 3，

三個 PostgreSQL Pod 是否會自動同步資料？

**答案：**

不會。

**會建立：**

postgres-0 postgres-1 postgres-2

**以及各自的 PVC：**

postgres-data-postgres-0 postgres-data-postgres-1 postgres-data-postgres-2

**但 StatefulSet 不會自動建立：**

- PostgreSQL Primary。
- PostgreSQL Standby。
- Streaming Replication。
- WAL Replication。
- 自動 Failover。

需要額外配置資料庫複寫機制， 或使用對應的 PostgreSQL Operator。

---

**Q9：**

~~~yaml
successfulJobsHistoryLimit: 5
~~~

是否代表 backup-pvc 裡面 只會保留最近五份備份檔案？

**答案：**

不會。

它代表保留最近五個成功完成的 Job 資源。

**備份檔案數量需要另外由：**

- backup.py。
- Cleanup Job。
- Cleanup CronJob。
- 備份工具。
- 儲存 Lifecycle Policy。

等機制管理。

---

**Q10：**

如果 FastAPI 更新至 v2 後執行 Rollback，

PostgreSQL 的資料與 backup-pvc 的備份檔案 是否也會自動回到舊版本？

**答案：**

不會。

Deployment Rollback 只還原歷史 Pod Template。

**不會自動還原：**

- ConfigMap 實際內容。
- Secret 實際內容。
- PostgreSQL 資料。
- PVC 內的檔案。
- Backup 檔案。

**資料復原需要對應的：**

- Backup Restore。
- VolumeSnapshot Restore。
- PostgreSQL PITR。
- 應用程式版本管理。

E-1 目前得分：9 / 10

**剩餘錯誤：**

內部 Service URL 誤用 HTTPS。

#### E-2. 整合故障排查（5 分）

**情境一：**

PostgreSQL Pending。

~~~bash
kubectl get pods -n rag
~~~

NAME READY

STATUS postgres-0

0/1 Pending

~~~bash
kubectl get pvc -n rag
~~~

NAME STATUS postgres-data-postgres-0

`Pending`

**發現：**

fast-storage 不存在。

也沒有可以匹配的 PV。

**Q1：**

PostgreSQL 無法啟動的原因是什麼？

**答案：**

因為 PVC 無法取得符合要求的持久化儲存。

**完整關係：**

~~~text
StorageClass 不存在
    ↓
無法動態配置 PV
    ↓
沒有可匹配的靜態 PV
    ↓
PVC Pending
    ↓
PostgreSQL Pod Pending
~~~

---

**Q2：**

應該如何解決？

重新 Build PostgreSQL Image 有用嗎？

**答案：**

重新 Build Image 沒有用。

問題出在儲存配置，而不是 Container Image。

**可以考慮：**

**方法一：**

建立 fast-storage， 並安裝及配置可用的 Storage Provisioner。

**方法二：**

使用 Cluster 已經存在且可用的 StorageClass。

**方法三：**

建立符合 PVC 要求的靜態 PV。

**例如需要符合：**

- storageClassName。
- 容量需求。
- Access Mode。
- Volume Mode。
- 其他綁定與排程條件。

**檢查指令：**

~~~bash
kubectl get storageclass
~~~

~~~bash
kubectl get pv
~~~

~~~bash
kubectl get pvc -n rag
~~~

~~~bash
kubectl describe pvc postgres-data-postgres-0 -n rag
~~~

**注意：**

如果 StatefulSet 或 PVC 尚未建立， 可以先修改 YAML 的 storageClassName。

但如果資源已經建立，

既有 PVC 的 storageClassName 與 StatefulSet 的 volumeClaimTemplates 具有不可變更限制。

**不能直接假設：**

修改 YAML

再執行 kubectl apply

就一定可以修改成功。

需要依照實際資源及資料狀態， 規劃安全的重建或資料遷移。

不應在正式環境直接刪除已有資料的 PVC。

##### 情境二：FastAPI Not Ready

~~~bash
kubectl get pods -n rag
~~~

NAME READY

STATUS RESTARTS fastapi-abc

0/1 Running

0 fastapi-def

0/1 Running

0 fastapi-ghi

0/1 Running

0 postgres-0 1/1 Running

`0`

發現 ConfigMap： data: DB_HOST: "postgres-db"

但實際存在的 PostgreSQL ClusterIP Service： metadata: name: postgres-service

**Q3：**

FastAPI 為什麼可能全部 Not Ready？

**答案：**

DB_HOST 設定與實際 Service 名稱不一致。

~~~text
FastAPI
    ↓
DB_HOST=postgres-db
    ↓
DNS 查詢 postgres-db
    ↓
找不到該 Service
    ↓
PostgreSQL 連線失敗
    ↓
/ready 回傳失敗結果
    ↓
readinessProbe 達到失敗門檻
    ↓
FastAPI Pod Not Ready
~~~

正確設定： data: DB_HOST: "postgres-service"

**注意：**

postgres-db 是故障排查題目中刻意設定的錯誤。

不是原本 A-2 的 ConfigMap 寫錯。

---

**Q4：**

修改 ConfigMap 後， 還需要做什麼操作，

才能讓三個 FastAPI Pod 取得新的 DB_HOST？

**答案：**

重新部署 FastAPI Pod。

**完整指令：**

~~~bash
kubectl apply -f 02-configmap.yaml
~~~

~~~bash
kubectl rollout restart deployment/fastapi -n rag
~~~

~~~bash
kubectl rollout status deployment/fastapi -n rag
~~~

**原因：**

envFrom 注入的環境變數， 不會隨 ConfigMap 更新而自動修改。

需要讓 Container 重新啟動， 取得最新設定。

**可以驗證：**

~~~bash
kubectl exec deployment/fastapi -n rag -- printenv DB_HOST
~~~

**預期：**

`postgres-service`

**注意：**

這個指令只會選擇一個 Pod。

如需確認所有副本， 應逐一驗證。

---

**Q5：**

如果所有 FastAPI Pod 都 Not Ready，

正常的 FastAPI Service 是否還有可用後端？

**答案：**

沒有。

Service 資源本身仍然存在。

ClusterIP 也可能仍然存在。

但是沒有符合就緒條件的 FastAPI 後端。

因此一般新請求無法正常轉發至可用的 FastAPI。

E-2 最終得分：5 / 5

#### E-3. kubectl 操作（5 分）

1. 查看 rag Namespace 所有 Pod、    Pod IP 與所在 Node。

~~~bash
kubectl get pods -n rag -o wide
~~~

---

2. 查看 fastapi-service 的 EndpointSlice。

~~~bash
kubectl get endpointslices -n rag -l kubernetes.io/service-name=fastapi-service
~~~

---

3. 查看 PostgreSQL 自動建立的 PVC 詳細資訊。

~~~bash
kubectl describe pvc postgres-data-postgres-0 -n rag
~~~

---

4. 將 fastapi Deployment 的 fastapi Container 更新成 rag-fastapi:v2。

~~~bash
kubectl set image deployment/fastapi fastapi=rag-fastapi:v2 -n rag
~~~

---

5. 從 postgres-backup CronJob 立即建立 manual-backup Job。

~~~bash
kubectl create job manual-backup --from=cronjob/postgres-backup -n rag
~~~

E-3 最終得分：5 / 5

情境 E 目前得分：19 / 20

<a id="s11"></a>

### 額外問題 2：192.168.1.101:30080 是怎麼來的？

**Q：**

**為什麼公司測試電腦的網址是：**

`http://192.168.1.101:30080`

192.168.1.101 並沒有寫在 Service YAML。

這個 IP 是哪裡來的？

**答案：**

192.168.1.101 是 Worker Node 本身的 IP。

不是 Service 配置的 IP。

**本題一開始已經假設：**

| Node Name | Node IP |
| --------------- | --------------- |
| control-plane | 192.168.1.100 |
| worker-1 | 192.168.1.101 |
| worker-2 | 192.168.1.102 |
| worker-3 | 192.168.1.103 |

**Service YAML 負責定義：**

~~~yaml
nodePort: 30080
~~~

**Node 本身已經具有：**

`192.168.1.101`

**兩者組合：**

Node IP + NodePort

**結果：**

`192.168.1.101:30080`

**本題使用 HTTP，因此完整 URL：**

`http://192.168.1.101:30080`

#### Node IP 是 Kubernetes 分配的嗎？

不一定。

Node IP 通常來自底層主機或雲端網路配置。

**例如：**

- 公司網路 DHCP。
- 固定 IP。
- 虛擬機網路配置。
- 雲端平台網路配置。
- Linux 主機網路設定。

Kubernetes 會記錄 Node 的相關網路資訊。

但 NodePort Service 並不負責替主機配置 IP。

#### 如何查看實際 Node IP？

~~~bash
kubectl get nodes -o wide
~~~

**假設輸出：**

NAME STATUS

INTERNAL-IP control-plane

Ready 192.168.1.100 worker-1 Ready 192.168.1.101 worker-2 Ready 192.168.1.102 worker-3 Ready 192.168.1.103

**INTERNAL-IP：**

Node 的內部網路 IP。

**EXTERNAL-IP：**

如果 Node 有對應的外部 IP， 可能會顯示該資訊。

公司電腦必須能夠連線至所使用的 Node IP。

#### 為什麼不需要在 Service 指定哪台 Node？

因為 NodePort Service 通常會在 符合網路配置的各 Node 提供相同 NodePort。

**假設：**

~~~yaml
nodePort: 30080
~~~

**可以透過：**

worker-1：192.168.1.101:30080

worker-2：192.168.1.102:30080

worker-3：192.168.1.103:30080

存取同一個 Service。

**不需要建立：**

worker-1 專屬的 Service。

worker-2 專屬的 Service。

worker-3 專屬的 Service。

**預設情境下：**

~~~text
公司電腦
    ↓
任意可達的 Worker Node:30080
    ↓
Service 網路機制
    ↓
符合條件的 FastAPI Pod
~~~

即使 worker-1 沒有 FastAPI Pod，

在預設 externalTrafficPolicy: Cluster 且網路配置正常的情況下，

仍然可以將流量轉發至其他 Node 上的 Pod。

#### NodePort 能否從公司電腦存取？

**需要符合：**

- 公司電腦可以連線至 Node IP。
- 防火牆允許 NodePort。
- 路由配置正確。
- Kubernetes Service 網路機制正常。
- 存在可用的後端 Pod。
- NodePort 允許在該 Node IP 上提供入口。

不能單純看到 NodePort， 就認定整間公司或網際網路都可以存取。

**也不代表 NodePort 已經具有：**

- 使用者認證。
- HTTPS。
- TLS。
- 網路隔離。

正式環境仍需相關安全設計。

<a id="s12"></a>

### 額外問題 3：FastAPI 的三種 Port 有什麼差異？

**Service YAML：**

~~~yaml
apiVersion: v1
kind: Service
metadata:
  name: fastapi-service
  namespace: rag
spec:
  type: NodePort
  selector:
    app: fastapi
  ports:
    - port: 80
      targetPort: 8000
      nodePort: 30080
      protocol: TCP
~~~

**三種 Port：**

1. nodePort。
2. port。
3. targetPort。

#### 1. nodePort

~~~yaml
nodePort: 30080
~~~

**用途：**

Node IP 上提供的 Service 存取入口。

**例如：**

`http://192.168.1.101:30080`

#### 2. port

~~~yaml
port: 80
~~~

**用途：**

Service 本身提供的存取 Port。

**例如：**

`http://fastapi-service:80`

ClusterIP Service 或 NodePort Service 都可以具有這個 Port。

#### 3. targetPort

~~~yaml
targetPort: 8000
~~~

**用途：**

Service 將流量轉發到後端 Pod 的目的 Port。

**例如：**

`10.244.1.5:8000`

#### 4. containerPort

~~~yaml
containerPort: 8000
~~~

**用途：**

在 Container 規格中宣告應用程式使用的 Port。

**注意：**

containerPort 不會自動讓 Python 程式 開始監聽 8000 Port。

真正的監聽行為由 FastAPI、 Uvicorn 或其他應用程式決定。

**例如：**

uvicorn main:app --host 0.0.0.0 --port 8000

#### 完整對照表

| 欄位 | 數值 | 用途 |
| --------------- | ------- | ------------------------ |
| nodePort | 30080 | Node 網路入口 |
| port | 80 | Service 存取入口 |
| targetPort | 8000 | 後端 Pod 的目的 Port |
| containerPort | 8000 | 宣告 Container Port |

#### 不同存取位置的 URL

| 存取方式 | URL |
| ---------------------- | ------------------------------- |
| 公司電腦經 worker-1 | http://192.168.1.101:30080 |
| 公司電腦經 worker-2 | http://192.168.1.102:30080 |
| 公司電腦經 worker-3 | http://192.168.1.103:30080 |
| 同 Namespace 的 Pod | http://fastapi-service:80 |
| 不同 Namespace 的 Pod | http://fastapi-service.rag:80 |
| 直接存取 Pod IP | http://10.244.1.5:8000 |
| Pod 內存取自己 | http://localhost:8000 |

**以上假設：**

- 網路可以到達對應位址。
- DNS 配置正常。
- FastAPI 已啟動。
- Service 有正常後端。
- 沒有額外 NetworkPolicy 或防火牆限制。

Pod IP 為教學假設。

#### 最簡單記憶方式

**公司電腦：**

Node IP + nodePort

**Cluster 內其他 Pod：**

Service Name + port

**直接存取 Pod：**

Pod IP + 應用程式監聽 Port

**Container 存取自己：**

localhost + 應用程式監聽 Port

<a id="s13"></a>

### 額外問題 4：為什麼不能使用 https://fastapi:8000？

**原本錯誤答案：**

`https://fastapi:8000`

這個網址同時存在三個問題。

**問題一：**

fastapi 是 Deployment 名稱。

**本題 Service 名稱是：**

`fastapi-service`

Kubernetes 不會因為建立 Deployment： metadata: name: fastapi

就自動建立名為 fastapi 的 Service DNS。

**問題二：**

8000 是 Pod 實際監聽的 Port。

但透過 Service 存取時， 本題 Service Port 是 80。

**問題三：**

本題沒有配置 HTTPS。

因此應該使用 HTTP。

#### 正確 URL

**公司電腦：**

`http://192.168.1.101:30080`

**Cluster 內部：**

`http://fastapi-service:80`

**直接存取 Pod：**

`http://10.244.1.5:8000`

#### 如果我把 Service 名稱改成 fastapi 呢？

假設修改： metadata: name: fastapi

**並且：**

~~~yaml
ports:
  - port: 8000
    targetPort: 8000
~~~

**那麼 Cluster 內部就可以使用：**

`http://fastapi:8000`

前提是 Service 存在， 而且 DNS、Pod 及網路都正常。

因此 URL 不是固定寫法。

**需要根據：**

- Service Name。
- Service Port。
- 應用程式協定。
- 存取位置。

決定。

<a id="s14"></a>

### 額外問題 5：HTTP 與 HTTPS 的差異

**HTTP：**

沒有 TLS 傳輸加密。

預設 Port：80。

**HTTPS：**

透過 TLS 提供傳輸加密及相關安全能力。

預設 Port：443。

| 協定 | 預設 Port | TLS |
| ------- | ----------- | ----- |
| HTTP | 80 | 否 |
| HTTPS | 443 | 是 |

**注意：**

HTTP 不一定只能使用 Port 80。

HTTPS 也不一定只能使用 Port 443。

**例如：**

**HTTP 可以使用：**

`http://fastapi-service:8000`

**HTTPS 可以使用：**

`https://fastapi-service:8443`

但前提是實際應用程式 在該 Port 提供相應的協定。

#### protocol: TCP 代表 HTTPS 嗎？

不代表。

**Service：**

~~~yaml
protocol: TCP
~~~

表示使用 TCP 傳輸。

HTTP 與 HTTPS 都可以使用 TCP。

**Kubernetes Service 不會單純因為：**

~~~yaml
protocol: TCP
~~~

就自動配置 TLS 憑證。

也不會自動將 HTTP 轉換成 HTTPS。

#### 未來如何提供 HTTPS？

**可以考慮：**

- Ingress Controller。
- Gateway API。
- Reverse Proxy。
- Load Balancer TLS Termination。
- 應用程式自行配置 TLS。

**例如：**

~~~text
公司使用者
    ↓
https://rag.company.com
    ↓
Ingress Controller
    ↓
TLS Termination
    ↓
FastAPI Service:80
    ↓
FastAPI Pod:8000
~~~

此時公司使用者可以使用 HTTPS， 而 Ingress 到 FastAPI 之間仍可能使用 HTTP。

是否需要內部 TLS， 需要根據安全需求及實際架構決定。

目前本題尚未配置以上機制。

因此統一使用 HTTP。

<a id="s15"></a>

### 額外問題 6：為什麼 DB_HOST 不是 Headless Service？

**Q：**

**ConfigMap：**

~~~yaml
DB_HOST: "postgres-db"
~~~

妳怎麼知道 FastAPI 不是使用 Headless Service？

**答案：**

FastAPI 可以使用 Headless Service。

不是一定要使用 ClusterIP Service。

**但是本題原始架構指定：**

FastAPI 與 Backup 使用 postgres-service。

而 postgres-db 是故障排查題目中 故意寫錯的 Service 名稱。

**本題存在兩個 PostgreSQL Service：**

`postgres-service`

`postgres-headless`

**不存在：**

`postgres-db`

因此不能假設 postgres-db 可以正常解析為 PostgreSQL Service。

#### 兩個 Service 都選擇相同 Pod

**ClusterIP Service：**

~~~yaml
apiVersion: v1
kind: Service
metadata:
  name: postgres-service
  namespace: rag
spec:
  type: ClusterIP
  selector:
    app: postgres
  ports:
    - port: 5432
      targetPort: 5432
~~~

**Headless Service：**

~~~yaml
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
~~~

**兩者都有：**

~~~yaml
selector:
  app: postgres
~~~

而 PostgreSQL Pod： metadata: labels: app: postgres

因此兩個 Service 都會選擇 具有 app: postgres Label 的 Pod。

Service 不會因為 Pod 是由 StatefulSet 建立， 就只能選擇其中一個 Service。

#### ClusterIP 的連線方式

**ConfigMap：**

~~~yaml
DB_HOST: "postgres-service"
~~~

~~~text
FastAPI
    ↓
DNS 查詢 postgres-service
    ↓
取得 ClusterIP
    ↓
10.96.0.30:5432
    ↓
Service 網路機制
    ↓
PostgreSQL Pod
    ↓
10.244.2.5:5432
~~~

**假設：**

ClusterIP = 10.96.0.30

Pod IP = 10.244.2.5

FastAPI 連接的是 ClusterIP。

Service 網路機制負責選擇後端。

#### Headless Service 的連線方式

**ConfigMap：**

~~~yaml
DB_HOST: "postgres-headless"
~~~

~~~text
FastAPI
    ↓
DNS 查詢 postgres-headless
    ↓
取得 Pod IP
    ↓
10.244.2.5:5432
    ↓
直接連接 PostgreSQL Pod
~~~

Headless Service 沒有一般 ClusterIP 虛擬 IP。

具有 Selector 的 Headless Service， 其 DNS 通常直接回傳符合條件的 Pod IP。

如果有多個就緒 Pod， DNS 可能回傳多個 Pod IP。

實際選擇哪個 IP， 取決於 DNS Resolver、Client、 資料庫 Driver 等行為。

不是由一般 ClusterIP Service 的 虛擬 IP 負載平衡機制決定。

#### 兩種方式比較

| 功能 | ClusterIP | Headless |
| ----------------------- | ----------- | ---------- |
| 固定 Service DNS 名稱 | 有 | 有 |
| 虛擬 ClusterIP | 有 | 無 |
| DNS 回傳 ClusterIP | 有 | 無 |
| DNS 直接回傳 Pod IP | 通常否 | 通常是 |
| Service 網路負載平衡 | 有 | 無 |
| StatefulSet Pod DNS | 非主要用途 | 適合 |
| FastAPI 連接資料庫 | 可以 | 可以 |

#### DB_HOST 可以設定成哪些名稱？

**假設：**

FastAPI 與 PostgreSQL 都位於 rag Namespace。

| DB_HOST | 能否連線 |
| ------------------------------- | ---------- |
| postgres-service | 可以 |
| postgres-headless | 可以 |
| postgres-0.postgres-headless | 可以 |
| postgres-db | 不行 |
| postgres | 通常不行 |
| 10.244.2.5 | 可以 |

**前提：**

- DNS 正常。
- PostgreSQL Pod 已就緒。
- PostgreSQL 監聽對應 Port。
- 網路及資料庫權限正常。
- 沒有其他同名 DNS 資源。

**postgres：**

本題是 StatefulSet 名稱。

沒有名為 postgres 的 Service。

因此不能直接假設 postgres 可以解析成資料庫的存取位址。

直接使用 Pod IP 也可能成功。

但 Pod IP 可能改變， 所以通常不建議直接硬編碼。

#### 本題的 Headless Service 是否必要？

本題使用 StatefulSet 穩定網路身分， 因此配置 postgres-headless 作為 governing Service。

**但是不需要強制另外建立：**

`postgres-service`

如果只使用 Headless Service， FastAPI 也可以連接 PostgreSQL。

**例如：**

~~~yaml
DB_HOST: "postgres-headless"
~~~

**本題建立額外 ClusterIP Service， 是為了區分：**

一般資料庫存取入口。

StatefulSet Pod 穩定網路身分。

這是架構設計上的選擇。

不是 Kubernetes 強制要求所有資料庫 都必須有兩個 Service。

<a id="s16"></a>

### 額外問題 7：StatefulSet 的 serviceName 到底做什麼？

**StatefulSet：**

~~~yaml
apiVersion: apps/v1
kind: StatefulSet
metadata:
  name: postgres
  namespace: rag
spec:
  serviceName: postgres-headless
  replicas: 1
~~~

**serviceName：**

指定提供 StatefulSet 網路身分的 Service 名稱。

**本題：**

~~~yaml
serviceName: postgres-headless
~~~

Headless Service： metadata: name: postgres-headless

兩者需要對應。

#### StatefulSet Pod DNS

**假設 Cluster DNS Domain 為：**

`cluster.local`

**Pod：**

`postgres-0`

**Headless Service：**

`postgres-headless`

**Namespace：**

`rag`

**完整 DNS：**

`postgres-0.postgres-headless.rag.svc.cluster.local`

**同 Namespace 內也可以使用較短名稱：**

`postgres-0.postgres-headless`

#### serviceName 是否代表其他 Pod 一定要使用 postgres-headless？

不是。

serviceName 主要用來建立 StatefulSet 的穩定網路身分。

FastAPI 要使用哪個資料庫入口， 是由 FastAPI 自己的應用程式設定決定。

**例如：**

~~~yaml
DB_HOST: "postgres-service"
~~~

**或者：**

~~~yaml
DB_HOST: "postgres-headless"
~~~

**或者：**

~~~yaml
DB_HOST: "postgres-0.postgres-headless"
~~~

都可能成立。

StatefulSet 不會自動強制所有 Client 使用 serviceName 指定的 Service。

<a id="s17"></a>

### 額外問題 8：如果 PostgreSQL 有三個 Pod 呢？

**假設將 StatefulSet 改成：**

~~~yaml
replicas: 3
~~~

**建立：**

postgres-0 postgres-1 postgres-2

每個 Pod 具有獨立 PVC。

如果沒有額外設定 PostgreSQL Replication，

這三個 PostgreSQL 可能是三套彼此獨立的資料庫。

**例如：**

**postgres-0：**

資料 A、B。

**postgres-1：**

資料 C、D。

**postgres-2：**

資料 E、F。

它們不會因為 StatefulSet 就自動同步成相同內容。

#### ClusterIP 選擇三個 PostgreSQL Pod

**假設：**

~~~text
postgres-service
    ├── postgres-0
    ├── postgres-1
    └── postgres-2
~~~

如果 Selector 同時匹配三個就緒 Pod，

新的資料庫連線可能被分配至不同 Pod。

**可能造成：**

使用者 A 寫入 postgres-0。

使用者 B 查詢 postgres-1。

postgres-1 裡面沒有剛剛寫入的資料。

因此資料庫不能只靠 Service 就實現高可用與資料同步。

#### 真正的 PostgreSQL HA

**需要額外管理：**

- Primary。
- Standby。
- WAL Replication。
- Failover。
- Leader Election。
- Read/Write Routing。
- Backup。
- Restore。

**例如：**

~~~text
postgres-primary-service
    ↓
目前的 Primary PostgreSQL
~~~

~~~text
postgres-replica-service
    ↓
可供讀取的 Standby PostgreSQL
~~~

~~~text
postgres-headless
    ↓
各個資料庫 Pod 的穩定 DNS
~~~

**可以透過：**

- PostgreSQL 原生複寫。
- CloudNativePG 等 PostgreSQL Operator。
- 其他資料庫高可用管理工具。

進行配置。

這些內容會在後續 Production 架構階段學習。

<a id="s18"></a>

### 額外問題 9：StatefulSet PVC 名稱怎麼來的？

**原本錯誤答案：**

`postgres-headless-postgres-0`

**正確答案：**

`postgres-data-postgres-0`

StatefulSet YAML： metadata: name: postgres spec: serviceName: postgres-headless replicas: 1 volumeClaimTemplates: - metadata: name: postgres-data

需要區分四個不同名稱。

| 欄位 | 名稱 |
| ---------------------------- | ------------------- |
| StatefulSet Name | postgres |
| serviceName | postgres-headless |
| volumeClaimTemplates Name | postgres-data |
| Pod Name | postgres-0 |

#### Pod 名稱公式

StatefulSet Name + "-" + Ordinal

postgres + "-" + 0

**結果：**

`postgres-0`

#### PVC 名稱公式

volumeClaimTemplates Name + "-" + Pod Name

postgres-data + "-" + postgres-0

**結果：**

`postgres-data-postgres-0`

#### 如果 replicas: 3

| Pod Name | PVC Name |
| ------------ | -------------------------- |
| postgres-0 | postgres-data-postgres-0 |
| postgres-1 | postgres-data-postgres-1 |
| postgres-2 | postgres-data-postgres-2 |

#### Pod DNS 名稱

Pod Name + "." + Headless Service Name + "." + Namespace + ".svc." + Cluster Domain

`postgres-0.postgres-headless.rag.svc.cluster.local`

#### 三種身分比較

| 類型 | 名稱 |
| ------------- | ----------------------------------- |
| Pod 身分 | postgres-0 |
| 儲存身分 | postgres-data-postgres-0 |
| 網路身分 | postgres-0.postgres-headless... |

不要把網路身分與儲存身分混在一起。

<a id="s19"></a>

### 額外問題 10：successfulJobsHistoryLimit 是管理什麼？

**CronJob：**

~~~yaml
successfulJobsHistoryLimit: 5
~~~

~~~yaml
failedJobsHistoryLimit: 2
~~~

**代表：**

保留最近五個成功 Job 資源。

保留最近兩個失敗 Job 資源。

**不是：**

只保留五份成功備份檔案。

只保留兩份失敗備份檔案。

**例如：**

每天凌晨執行 PostgreSQL Backup。

**執行七天後，Kubernetes 可能保留：**

Backup Job 3 Backup Job 4 Backup Job 5 Backup Job 6 Backup Job 7

共五個成功 Job。

**但是 backup-pvc 裡面仍可能存在：**

~~~text
/backup/
├── backup-1.sql
├── backup-2.sql
├── backup-3.sql
├── backup-4.sql
├── backup-5.sql
├── backup-6.sql
└── backup-7.sql
~~~

共七份備份檔案。

刪除 Job 1、Job 2，

**不會因此自動刪除：**

`backup-1.sql`

`backup-2.sql`

因為備份檔案儲存在獨立 PVC 裡。

#### 如何只保留最近五份備份？

需要自行設計備份保留邏輯。

**例如 backup.py：**

1. 建立新的備份。
2. 確認備份成功。
3. 找出既有備份檔案。
4. 根據備份日期排序。
5. 保留最近五份符合條件的成功備份。
6. 清理超過保留政策的備份。

也可以另外使用 Cleanup CronJob。

**注意：**

不應在新備份尚未確認成功前， 就貿然刪除原本可用的備份。

#### 功能比較

| 功能 | 管理對象 |
| ---------------------------- | ------------------ |
| successfulJobsHistoryLimit | 成功 Job 資源 |
| failedJobsHistoryLimit | 失敗 Job 資源 |
| ttlSecondsAfterFinished | 已完成的 Job |
| Backup Retention Policy | 實際備份資料 |
| PVC | 持久化儲存空間 |

<a id="s20"></a>

### 額外問題 11：EndpointSlice 是什麼？

Service： metadata: name: fastapi-service spec: selector: app: fastapi

Kubernetes 會透過 EndpointSlice 記錄 Service 對應的後端端點資訊。

**例如：**

**FastAPI Pod 1：**

`10.244.1.5:8000`

**FastAPI Pod 2：**

`10.244.2.8:8000`

**FastAPI Pod 3：**

`10.244.3.9:8000`

~~~text
Service
    ↓
EndpointSlice
    ├── 10.244.1.5:8000
    ├── 10.244.2.8:8000
    └── 10.244.3.9:8000
~~~

**EndpointSlice 可以記錄：**

- 後端 Pod IP。
- Port。
- Ready 狀態。
- Node 相關資訊。
- 對應 Pod 資源資訊。

**注意：**

EndpointSlice 本身是描述後端端點的資源。

它不是實際轉發封包的 Proxy。

實際流量由 kube-proxy 或其他 Service 網路資料平面處理。

#### 如何查詢某個 Service 的 EndpointSlice？

~~~bash
kubectl get endpointslices -n rag -l kubernetes.io/service-name=fastapi-service
~~~

**指令拆解：**

~~~bash
kubectl get endpointslices：
~~~

查看 EndpointSlice。

**-n rag：**

指定 Namespace。

**-l：**

使用 Label Selector。

**kubernetes.io/service-name：**

EndpointSlice 對應 Service 的 Label。

**fastapi-service：**

要查詢的 Service 名稱。

#### 查看完整內容

~~~bash
kubectl get endpointslices -n rag \
~~~

-l kubernetes.io/service-name=fastapi-service \

-o yaml

**注意：**

一個 Service 可能對應多個 EndpointSlice。

EndpointSlice 名稱也不一定 與 Service 名稱完全相同。

因此使用 Label Selector 查詢比較方便。

#### EndpointSlice 與 readinessProbe

假設 Pod 2 Not Ready。

**EndpointSlice 可能仍然包含：**

`10.244.2.8`

**但是：**

~~~yaml
conditions:
  ready: false
~~~

Service 網路機制會依照端點狀態， 避開不符合就緒條件的後端。

**因此：**

Not Ready 不一定代表該 Pod IP 會從 EndpointSlice 完全消失。

<a id="s21"></a>

### 額外問題 12：kubectl set image 如何使用？

**指令：**

~~~bash
kubectl set image deployment/fastapi fastapi=rag-fastapi:v2 -n rag
~~~

**完整語法：**

~~~bash
kubectl set image \
~~~

deployment/DEPLOYMENT_NAME \

CONTAINER_NAME=IMAGE \

-n NAMESPACE

**本題：**

**Deployment Name：**

`fastapi`

**Container Name：**

`fastapi`

**Image：**

`rag-fastapi:v2`

**Namespace：**

`rag`

#### 執行後的運作方式

~~~bash
kubectl set image     ↓ 修改 Deployment 的 Pod Template     ↓ Deployment Controller 偵測變更     ↓ 建立或使用對應新版 Template 的 ReplicaSet     ↓ 逐步建立新版 Pod     ↓ 執行 startupProbe     ↓ 執行 readinessProbe     ↓ 新版 Pod Available     ↓ 逐步移除舊版 Pod
~~~

**查看更新進度：**

~~~bash
kubectl rollout status deployment/fastapi -n rag
~~~

**查看歷史：**

~~~bash
kubectl rollout history deployment/fastapi -n rag
~~~

**回滾：**

~~~bash
kubectl rollout undo deployment/fastapi -n rag
~~~

**注意：**

~~~bash
kubectl set image 修改的是 Cluster 裡的資源。
~~~

不會自動修改本機 Git 專案中的 YAML。

如果之後再次套用仍然使用 v1 的 YAML， 可能把 Image 改回 v1。

正式環境應讓部署資源與版本控制保持一致。

<a id="s22"></a>

### 額外問題 13：如何手動執行 Backup CronJob？

**原本：**

CronJob：postgres-backup

**排程：**

每天凌晨 3 點。

現在希望立即進行備份。

不需要修改 schedule。

**可以使用：**

~~~bash
kubectl create job manual-backup --from=cronjob/postgres-backup -n rag
~~~

**指令拆解：**

~~~bash
kubectl create job：
~~~

建立 Job。

**manual-backup：**

新的 Job 名稱。

**--from=cronjob/postgres-backup：**

使用 postgres-backup 的 Job Template。

**-n rag：**

指定 Namespace。

#### 運作流程

~~~text
postgres-backup CronJob
    ↓
讀取 jobTemplate
    ↓
建立 manual-backup Job
    ↓
Job Controller 建立 Pod
    ↓
執行 backup.py
    ↓
資料寫入 backup-pvc
~~~

**查看：**

~~~bash
kubectl get jobs -n rag
~~~

~~~bash
kubectl describe job manual-backup -n rag
~~~

~~~bash
kubectl logs job/manual-backup -n rag
~~~

**等待成功：**

~~~bash
kubectl wait --for=condition=complete \
~~~

job/manual-backup \

-n rag \

`--timeout=600s`

**注意：**

manual-backup 是另外建立的 Job。

不會改變原 CronJob 的排程。

也不應假設手動建立的 Job， 一定受到原 CronJob concurrencyPolicy: Forbid 所提供的排程互斥保護。

因此執行手動備份前， 應確認是否有其他備份正在進行。

<a id="s23"></a>

## 五、完整部署順序

以下是未來 Cluster 實作時可以採用的順序。

並非所有資源都必須嚴格依照此順序建立。

但可以降低依賴關係造成的排查難度。

### 步驟一：確認 Kubernetes Cluster

~~~bash
kubectl get nodes -o wide
~~~

~~~bash
kubectl get storageclass
~~~

~~~bash
kubectl get pv
~~~

**確認：**

- Node 狀態正常。
- Node IP 正確。
- StorageClass 存在。
- 儲存配置機制正常。

### 步驟二：建立 Namespace

~~~bash
kubectl apply -f k8s/01-namespace.yaml
~~~

**確認：**

~~~bash
kubectl get namespaces
~~~

### 步驟三：建立 ConfigMap 與 Secret

~~~bash
kubectl apply -f k8s/02-configmap.yaml
~~~

~~~bash
kubectl apply -f k8s/03-secret.yaml
~~~

**確認：**

~~~bash
kubectl get configmap -n rag
~~~

~~~bash
kubectl get secret -n rag
~~~

### 步驟四：建立 Backup PVC

~~~bash
kubectl apply -f k8s/09-backup-pvc.yaml
~~~

**確認：**

~~~bash
kubectl get pvc -n rag
~~~

**如果 StorageClass 使用：**

~~~yaml
volumeBindingMode: WaitForFirstConsumer
~~~

PVC 在沒有使用它的 Pod 之前， 可能暫時維持 Pending。

不一定代表故障。

### 步驟五：建立 PostgreSQL Service

~~~bash
kubectl apply -f k8s/04-postgres-headless.yaml
~~~

~~~bash
kubectl apply -f k8s/05-postgres-service.yaml
~~~

**確認：**

~~~bash
kubectl get svc -n rag
~~~

**預期存在：**

`postgres-headless`

`postgres-service`

### 步驟六：建立 PostgreSQL StatefulSet

~~~bash
kubectl apply -f k8s/06-postgres-statefulset.yaml
~~~

**確認：**

~~~bash
kubectl get statefulset -n rag
~~~

~~~bash
kubectl get pods -n rag -o wide
~~~

~~~bash
kubectl get pvc -n rag
~~~

~~~bash
kubectl get pv
~~~

**等待：**

~~~bash
kubectl rollout status statefulset/postgres \
~~~

-n rag \

`--timeout=600s`

**預期：**

postgres-0 正常啟動且 Ready。

postgres-data-postgres-0 PVC Bound。

### 步驟七：建立 FastAPI Deployment

~~~bash
kubectl apply -f k8s/07-fastapi-deployment.yaml
~~~

**確認：**

~~~bash
kubectl get deployments -n rag
~~~

~~~bash
kubectl get rs -n rag
~~~

~~~bash
kubectl get pods -n rag -o wide
~~~

**等待：**

~~~bash
kubectl rollout status deployment/fastapi \
~~~

-n rag \

`--timeout=600s`

**預期：**

三個 FastAPI Pod 都正常 Ready。

### 步驟八：建立 FastAPI NodePort Service

~~~bash
kubectl apply -f k8s/08-fastapi-service.yaml
~~~

**確認：**

~~~bash
kubectl get services -n rag
~~~

**查看後端：**

~~~bash
kubectl get endpointslices -n rag \
~~~

-l kubernetes.io/service-name=fastapi-service

### 步驟九：測試 FastAPI

**公司測試電腦：**

~~~bash
curl http://192.168.1.101:30080/health
~~~

**或者瀏覽器：**

`http://192.168.1.101:30080/docs`

**注意：**

/docs 必須是 FastAPI 應用程式有開啟的功能。

**也可以測試：**

`http://192.168.1.101:30080/ready`

**預期：**

應用程式回傳成功的健康檢查結果。

### 步驟十：建立 Backup CronJob

~~~bash
kubectl apply -f k8s/10-backup-cronjob.yaml
~~~

**確認：**

~~~bash
kubectl get cronjobs -n rag
~~~

**手動測試：**

~~~bash
kubectl create job manual-backup \
~~~

--from=cronjob/postgres-backup \

-n rag

**查看：**

~~~bash
kubectl get jobs -n rag
~~~

~~~bash
kubectl logs job/manual-backup -n rag
~~~

**最後需要確認：**

備份檔案確實寫入 backup-pvc。

備份檔案可以成功進行復原。

不能只看到 Job Complete， 就直接認定所有備份內容都沒有問題。

<a id="s24"></a>

## 六、完整資源數量統計

**假設：**

- 初次部署完成。
- FastAPI 有三個副本。
- PostgreSQL 有一個副本。
- 不計入執行中或已完成的 Backup Pod。
- 兩個 PVC 均成功配置儲存。

| Kubernetes Resource | 數量 |
| --------------------- | ------ |
| Namespace | 1 |
| ConfigMap | 1 |
| Secret | 1 |
| Deployment | 1 |
| ReplicaSet | 1 |
| StatefulSet | 1 |
| Service | 3 |
| FastAPI Pod | 3 |
| PostgreSQL Pod | 1 |
| PVC | 2 |
| PV | 2 |
| CronJob | 1 |
| emptyDir | 3 |

**手動撰寫 YAML 數量：**

10 份。

**Kubernetes 自動建立：**

- ReplicaSet。
- FastAPI Pod。
- PostgreSQL Pod。
- StatefulSet PVC。
- EndpointSlice。
- 排程觸發後的 Job 與 Pod。

**儲存配置機制自動建立：**

- PostgreSQL PVC 對應的 PV。
- Backup PVC 對應的 PV。

**注意：**

EndpointSlice 數量不是固定值。

Job、Pod 及 ReplicaSet 數量 也可能隨更新、備份排程、 歷史保留策略而改變。

emptyDir 不是獨立的 Kubernetes API Resource。

不需要另外使用 kubectl apply 建立。

<a id="s25"></a>

## 七、完整 Resource 引用關係

### 1. Namespace

`rag`

所有本題 Namespace 層級資源均使用： metadata: namespace: rag

### 2. ConfigMap

`rag-config`

**被以下元件引用：**

**FastAPI Deployment：**

`envFrom.configMapRef.name`

**PostgreSQL StatefulSet：**

`env.valueFrom.configMapKeyRef.name`

**Backup CronJob：**

`envFrom.configMapRef.name`

### 3. Secret

`rag-secret`

**被以下元件引用：**

**FastAPI Deployment：**

`envFrom.secretRef.name`

**PostgreSQL StatefulSet：**

`env.valueFrom.secretKeyRef.name`

**Backup CronJob：**

`envFrom.secretRef.name`

### 4. FastAPI Service

`fastapi-service`

**透過：**

~~~yaml
selector:
  app: fastapi
~~~

**選擇：**

~~~yaml
template:
  metadata:
    labels:
      app: fastapi
~~~

### 5. PostgreSQL Services

`postgres-headless`

`postgres-service`

**兩者透過：**

~~~yaml
selector:
  app: postgres
~~~

**選擇：**

~~~yaml
template:
  metadata:
    labels:
      app: postgres
~~~

### 6. StatefulSet serviceName

~~~yaml
serviceName: postgres-headless
~~~

**對應：**

Service metadata.name: postgres-headless

### 7. PostgreSQL Volume

~~~yaml
volumeMounts.name: postgres-data
~~~

**對應：**

~~~yaml
volumeClaimTemplates.metadata.name: postgres-data
~~~

### 8. FastAPI emptyDir

~~~yaml
volumeMounts.name: temp-data
~~~

**對應：**

~~~yaml
volumes.name: temp-data
~~~

### 9. Backup PVC

~~~yaml
volumeMounts.name: backup-data
~~~

**對應：**

~~~yaml
volumes.name: backup-data
~~~

**而：**

~~~yaml
persistentVolumeClaim.claimName: backup-pvc
~~~

**對應：**

PVC metadata.name: backup-pvc

### 10. StorageClass

~~~yaml
storageClassName: fast-storage
~~~

**由以下兩種 PVC 使用：**

`postgres-data-postgres-0`

`backup-pvc`

**前提：**

Cluster 具有可用的 fast-storage。

<a id="s26"></a>

## 八、所有 YAML 欄位層級總整理

### Resource 層級

~~~text
apiVersion
kind
metadata
spec
~~~

### metadata 層級

~~~text
name
namespace
labels
annotations
~~~

### Deployment spec 層級

~~~text
replicas
selector
strategy
template
revisionHistoryLimit
progressDeadlineSeconds
minReadySeconds
~~~

### StatefulSet spec 層級

~~~text
serviceName
replicas
selector
template
volumeClaimTemplates
~~~

### Service spec 層級

~~~text
type
clusterIP
selector
ports
 Service ports 列表元素：
port
targetPort
nodePort
protocol
~~~

### CronJob spec 層級

~~~text
schedule
timeZone
concurrencyPolicy
suspend
successfulJobsHistoryLimit
failedJobsHistoryLimit
jobTemplate
~~~

### Job spec 層級

~~~text
completions
parallelism
backoffLimit
template
ttlSecondsAfterFinished
~~~

### Pod spec 層級

~~~text
containers
volumes
nodeSelector
restartPolicy
~~~

### Container 層級

~~~text
name
image
command
args
ports
env
envFrom
volumeMounts
startupProbe
livenessProbe
readinessProbe
resources
~~~

### VolumeMount 層級

~~~text
name
mountPath
readOnly
subPath
~~~

### Volume 層級

~~~text
name
emptyDir
hostPath
persistentVolumeClaim
configMap
secret
~~~

### PVC spec 層級

~~~text
storageClassName
accessModes
resources
dataSource
~~~

### Probe 層級

~~~text
httpGet
tcpSocket
exec
grpc
initialDelaySeconds
periodSeconds
timeoutSeconds
failureThreshold
successThreshold
~~~

<a id="s27"></a>

## 九、完整 kubectl 指令總整理

~~~bash
# 查看 Kubernetes Node
kubectl get nodes

# 查看 Node IP
kubectl get nodes -o wide

# 查看所有 Namespace
kubectl get namespaces

# 查看 Deployment
kubectl get deployments -n rag

# 查看 ReplicaSet
kubectl get rs -n rag

# 查看 StatefulSet
kubectl get statefulsets -n rag

# 查看 Pod
kubectl get pods -n rag

# 查看 Pod IP 與所在 Node
kubectl get pods -n rag -o wide

# 持續觀察 Pod 狀態
kubectl get pods -n rag -w

# 查看指定 Label 的 Pod
kubectl get pods -n rag -l app=fastapi

# 查看 PostgreSQL Pod
kubectl get pods -n rag -l app=postgres

# 查看 Service
kubectl get svc -n rag

# 查看 FastAPI Service 詳細資訊
kubectl describe svc fastapi-service -n rag

# 查看所有 EndpointSlice
kubectl get endpointslices -n rag

# 查看 FastAPI Service 對應的 EndpointSlice
kubectl get endpointslices -n rag \
  -l kubernetes.io/service-name=fastapi-service

# 查看 PostgreSQL Service 對應的 EndpointSlice
kubectl get endpointslices -n rag \
  -l kubernetes.io/service-name=postgres-service

# 查看 ConfigMap
kubectl get cm -n rag

# 查看指定 ConfigMap
kubectl get cm rag-config -n rag -o yaml

# 查看 Secret
kubectl get secrets -n rag

# 查看 StorageClass
kubectl get sc

# 查看 PV
kubectl get pv

# 查看 PVC
kubectl get pvc -n rag

# 查看 PostgreSQL PVC 詳細資訊
kubectl describe pvc postgres-data-postgres-0 -n rag

# 查看 Backup PVC 詳細資訊
kubectl describe pvc backup-pvc -n rag

# 查看 CronJob
kubectl get cronjobs -n rag

# 查看 Job
kubectl get jobs -n rag

# 查看 DaemonSet
kubectl get daemonsets -n rag

# 查看 PostgreSQL Pod 詳細資訊
kubectl describe pod postgres-0 -n rag

# 查看 PostgreSQL Logs
kubectl logs postgres-0 -n rag

# 查看指定 FastAPI Pod
kubectl describe pod fastapi-abc -n rag

# 查看 FastAPI Logs
kubectl logs fastapi-abc -n rag

# 查看前一次 Container Logs
kubectl logs fastapi-abc -c fastapi -n rag --previous

# 查看 Events
kubectl get events -n rag

# 查看 FastAPI 環境變數 DB_HOST
kubectl exec deployment/fastapi -n rag -- printenv DB_HOST

# 查看 FastAPI 環境變數 DB_PORT
kubectl exec deployment/fastapi -n rag -- printenv DB_PORT

# 更新 FastAPI Image
kubectl set image deployment/fastapi \
  fastapi=rag-fastapi:v2 \
  -n rag

# 查看 Deployment 更新進度
kubectl rollout status deployment/fastapi -n rag

# 查看 Deployment 歷史版本
kubectl rollout history deployment/fastapi -n rag

# 回滾至上一個版本
kubectl rollout undo deployment/fastapi -n rag

# 回滾至 Revision 1
kubectl rollout undo deployment/fastapi \
  --to-revision=1 \
  -n rag

# 重新部署 FastAPI
kubectl rollout restart deployment/fastapi -n rag

# 手動建立 Backup Job
kubectl create job manual-backup \
  --from=cronjob/postgres-backup \
  -n rag

# 查看 Backup Job 詳細資訊
kubectl describe job manual-backup -n rag

# 查看 Backup Job Logs
kubectl logs job/manual-backup -n rag

# 等待 Backup Job 成功完成
kubectl wait --for=condition=complete \
  job/manual-backup \
  -n rag \
  --timeout=600s

# 查看 Kubernetes 資源名稱與簡寫
kubectl api-resources
~~~

<a id="s28"></a>

## 十、實際故障排查流程

### 情境一：PostgreSQL Pod Pending

**第一步：**

~~~bash
kubectl get pods -n rag -o wide
~~~

**第二步：**

~~~bash
kubectl describe pod postgres-0 -n rag
~~~

**第三步：**

~~~bash
kubectl get pvc -n rag
~~~

**第四步：**

~~~bash
kubectl describe pvc postgres-data-postgres-0 -n rag
~~~

**第五步：**

~~~bash
kubectl get sc
~~~

~~~bash
kubectl get pv
~~~

**檢查：**

- StorageClass 是否存在。
- PVC 是否 Bound。
- Storage Provisioner 是否正常。
- PV 容量是否足夠。
- Access Mode 是否符合。
- Node 排程條件是否符合。

### 情境二：FastAPI Running、Not Ready

~~~bash
kubectl get pods -n rag
~~~

~~~bash
kubectl describe pod fastapi-abc -n rag
~~~

~~~bash
kubectl logs fastapi-abc -n rag
~~~

**查看 ConfigMap：**

~~~bash
kubectl get cm rag-config -n rag -o yaml
~~~

**查看環境變數：**

~~~bash
kubectl exec fastapi-abc -n rag -- printenv DB_HOST
~~~

**查看 PostgreSQL Service：**

~~~bash
kubectl get svc postgres-service -n rag
~~~

**查看 PostgreSQL Service 後端：**

~~~bash
kubectl get endpointslices -n rag \
~~~

-l kubernetes.io/service-name=postgres-service

**檢查：**

- DB_HOST 是否正確。
- DB_PORT 是否正確。
- PostgreSQL 是否 Ready。
- DNS 是否正常。
- 資料庫帳號密碼是否正確。
- readinessProbe 是否設定正確。
- /ready API 是否正常。

### 情境三：公司電腦無法存取 FastAPI

**第一步：**

確認 Node IP。

~~~bash
kubectl get nodes -o wide
~~~

**第二步：**

確認 Service 的 Port。

~~~bash
kubectl get svc fastapi-service -n rag
~~~

**第三步：**

確認 NodePort。

~~~bash
kubectl describe svc fastapi-service -n rag
~~~

**第四步：**

確認可用後端。

~~~bash
kubectl get endpointslices -n rag \
~~~

-l kubernetes.io/service-name=fastapi-service

**第五步：**

確認 Pod Ready。

~~~bash
kubectl get pods -n rag -l app=fastapi
~~~

**第六步：**

確認公司電腦的網路及防火牆。

**Windows PowerShell：**

Test-NetConnection 192.168.1.101 -Port 30080

**測試 HTTP：**

~~~bash
curl http://192.168.1.101:30080/health
~~~

**檢查：**

- Node IP 是否正確。
- NodePort 是否正確。
- Service Selector 是否正確。
- targetPort 是否正確。
- FastAPI 是否監聽 0.0.0.0:8000。
- Pod 是否 Ready。
- 公司網路是否能連線至 Node。

### 情境四：CronJob 沒有正常備份

~~~bash
kubectl get cronjobs -n rag
~~~

~~~bash
kubectl describe cronjob postgres-backup -n rag
~~~

~~~bash
kubectl get jobs -n rag
~~~

~~~bash
kubectl get pods -n rag
~~~

~~~bash
kubectl get pvc -n rag
~~~

**檢查：**

- schedule 是否正確。
- timeZone 是否正確。
- suspend 是否為 true。
- 前一次 Job 是否仍在執行。
- Backup PVC 是否可用。
- Image 是否正常。
- backup.py 是否存在。
- 資料庫連線是否正常。
- /backup 是否可寫入。

**如果 Job 已經建立：**

~~~bash
kubectl describe job JOB_NAME -n rag
~~~

~~~bash
kubectl logs job/JOB_NAME -n rag
~~~

### 情境五：FastAPI RollingUpdate 卡住

~~~bash
kubectl rollout status deployment/fastapi -n rag
~~~

~~~bash
kubectl get rs -n rag
~~~

~~~bash
kubectl get pods -n rag -o wide
~~~

~~~bash
kubectl describe deployment fastapi -n rag
~~~

**檢查：**

- 新版 Pod 是否 Pending。
- Image 是否可以下載。
- Cluster 資源是否足夠。
- startupProbe 是否超時。
- readinessProbe 是否失敗。
- ConfigMap 與 Secret 是否正確。
- 新舊版本是否相容。
- maxSurge 是否需要額外資源。
- maxUnavailable 是否允許降低可用數量。

<a id="s29"></a>

## 十一、本題曾經犯過的錯誤

### 錯誤 1：NodePort 外部存取網址

**原本：**

`https://fastapi:8000`

**正確：**

`http://192.168.1.101:30080`

**原因：**

外部透過 NodePort 存取時， 應使用可達的 Node IP 與 nodePort。

Node IP 來自 Cluster 主機網路配置。

不是 Service YAML 自行產生的 IP。

### 錯誤 2：Cluster 內部 Service URL

**原本：**

`https://fastapi:8000`

**後來修正：**

`https://fastapi-service:80`

**仍然有一個錯誤：**

使用了 HTTPS。

**完整正確：**

`http://fastapi-service:80`

本題沒有 TLS 配置。

### 錯誤 3：StatefulSet PVC 名稱

**錯誤：**

`postgres-headless-postgres-0`

**正確：**

`postgres-data-postgres-0`

**PVC Name：**

volumeClaimTemplates Name + "-" + Pod Name

與 Headless Service 名稱無關。

### 錯誤 4：認為 Job History 是備份檔案數量

**錯誤：**

~~~yaml
successfulJobsHistoryLimit: 5
~~~

代表保留五份備份檔案。

**正確：**

代表保留五個成功 Job 資源。

備份檔案由其他保留機制管理。

### 錯誤 5：Backup Volume 名稱不符合題目要求

**第一次：**

~~~yaml
volumeMounts:
  - name: backup-volume
volumes:
  - name: backup-volume
~~~

兩者名稱一致， 本身可以是合法的 Volume 名稱。

**但是本題指定：**

`backup-data`

因此屬於未完全符合題目需求。

### 錯誤 6：Backup Volume 縮排錯誤

**第一次提交：**

~~~yaml
readOnly: false
~~~

使用了不正確的 Tab 縮排。

**正確：**

~~~yaml
volumeMounts:
  - name: backup-data
    mountPath: /backup
    readOnly: false
~~~

YAML 縮排應統一使用空格。

另外，PostgreSQL Secret Key 附近 也應清除多餘 Tab，避免解析問題。

### 錯誤 7：修正 Volume 名稱時只改了一邊

**第二次提交：**

~~~yaml
volumeMounts:
  - name: backup-volume
    mountPath: /backup
    readOnly: false
volumes:
  - name: backup-data
    persistentVolumeClaim:
      claimName: backup-pvc
~~~

**錯誤原因：**

backup-volume 不等於 backup-data。

volumeMounts 找不到相符的 Volume。

這會造成 Pod Template 無法通過正常 API 驗證。

**正確：**

~~~yaml
volumeMounts:
  - name: backup-data
    mountPath: /backup
    readOnly: false
volumes:
  - name: backup-data
    persistentVolumeClaim:
      claimName: backup-pvc
~~~

前兩個 name 必須相同。

claimName 必須是實際 PVC 名稱。

### 錯誤 8：StorageClass 故障排查不完整

**原本：**

修改 PVC 到有的資源請求。

**補充完整答案：**

確認 StorageClass、PV 與 PVC 配置。

建立缺少的 StorageClass 與 Provisioner，

或者使用其他相容的儲存配置。

既有 StatefulSet 與 PVC 有不可變更限制。

必要時需要安全重建或遷移。

重新 Build Image 無法解決此問題。

### 錯誤 9：FastAPI Not Ready 原因

**原本回答：**

因為 PostgreSQL 使用的是 Service。

**更精確答案：**

DB_HOST 與 PostgreSQL Service 名稱不一致。

**錯誤：**

~~~yaml
DB_HOST: "postgres-db"
~~~

**正確：**

~~~yaml
DB_HOST: "postgres-service"
~~~

修改後需要重新部署使用 envFrom 的 FastAPI Pod。

### 錯誤 10：忘記 EndpointSlice 查詢指令

**正確：**

~~~bash
kubectl get endpointslices -n rag \
~~~

-l kubernetes.io/service-name=fastapi-service

### 錯誤 11：沒有指定要查詢的 PVC

**原本：**

~~~bash
kubectl describe pvc -n rag
~~~

這會查看 Namespace 內 PVC 的詳細資訊。

題目要求指定 PostgreSQL PVC。

**正確：**

~~~bash
kubectl describe pvc postgres-data-postgres-0 -n rag
~~~

### 錯誤 12：忘記更新 Image 指令

**正確：**

~~~bash
kubectl set image deployment/fastapi fastapi=rag-fastapi:v2 -n rag
~~~

### 錯誤 13：忘記手動執行 CronJob 的指令

**正確：**

~~~bash
kubectl create job manual-backup --from=cronjob/postgres-backup -n rag
~~~

<a id="s30"></a>

## 十二、本題核心觀念總整理

1. Namespace 用於組織 Namespace 層級資源。

2. Namespace 本身是 Cluster 層級資源。

3. ConfigMap 用來保存非敏感設定。

4. ConfigMap 的 data 值必須是字串。

5. Secret 用來保存敏感資料。

6. Secret 的 stringData 可以輸入原始字串。

7. Base64 不是加密。

8. envFrom 會直接使用 ConfigMap 或 Secret 的 Key 作為 Container 環境變數名稱。

9. env 搭配 valueFrom 可以重新指定環境變數名稱。

10. PostgreSQL Image 使用 POSTGRES_USER、 POSTGRES_PASSWORD、POSTGRES_DB 進行初始化。

11. 修改初始化環境變數不會自動修改既有資料庫。

12. Deployment 適合持續提供服務的 FastAPI。

13. StatefulSet 適合需要穩定身分及持久化儲存的資料庫。

14. StatefulSet 不會自動建立資料庫複寫。

15. StatefulSet 的 serviceName 用於穩定網路身分。

16. StatefulSet 的 volumeClaimTemplates 用於配置各 Pod 的專屬 PVC。

17. volumeClaimTemplates 與 template 位於同一層。

18. StatefulSet Pod 名稱為 StatefulSet Name 加序號。

19. StatefulSet PVC 名稱為 Claim Template Name 加 Pod Name。

20. PVC 命名與 Headless Service 名稱無關。

21. PostgreSQL Pod 重建後可以重新使用原本 PVC。

22. Headless Service 使用 clusterIP: None。

23. Headless Service 不提供一般 ClusterIP 虛擬 IP。

24. Headless Service 的 DNS 可以直接回傳 Pod IP。

25. ClusterIP Service 提供穩定的虛擬 IP 入口。

26. 多個 Service 可以選擇相同 Pod。

27. FastAPI 可以使用 ClusterIP 或 Headless Service 連接 PostgreSQL。

28. StatefulSet 的 serviceName 不會強制其他應用程式 使用該 Service。

29. DB_HOST 是應用程式設定值。

30. Kubernetes 不會自動替 Python 建立資料庫連線。

31. DB_HOST 必須對應可以正確解析及連線的主機名稱。

32. Deployment 名稱不會自動成為 Service DNS 名稱。

33. Service Selector 使用 Pod Label 選擇後端。

34. EndpointSlice 用來描述 Service 後端端點。

35. EndpointSlice 本身不是封包轉發元件。

36. 可以透過 kubernetes.io/service-name Label 查詢對應的 EndpointSlice。

37. NodePort Service 同時具有 ClusterIP 功能。

38. Node IP 來自 Node 的主機網路配置。

39. NodePort 來自 Service YAML。

40. 公司電腦透過 NodePort 存取時， 使用可達的 Node IP 加 nodePort。

41. Cluster 內部透過 Service 存取時， 使用 Service Name 加 port。

42. Service targetPort 是後端 Pod 的目的 Port。

43. containerPort 不會自動讓應用程式開始監聽。

44. HTTP 預設 Port 為 80。

45. HTTPS 預設 Port 為 443。

46. protocol: TCP 不代表自動提供 HTTPS。

47. HTTP 與 HTTPS 必須根據實際 TLS 配置判斷。

48. volumes 屬於 Pod 層級。

49. volumeMounts 屬於 Container 層級。

50. volumeMounts.name 必須對應 Volume 名稱。

51. persistentVolumeClaim.claimName 必須對應實際 PVC 名稱。

52. emptyDir 是 Pod 專屬的暫存空間。

53. 三個 FastAPI Pod 具有三個獨立的 emptyDir。

54. emptyDir 可以在原 Pod 的 Container 重啟後保留。

55. emptyDir 會隨 Pod 刪除而消失。

56. readOnly 預設為 false。

57. 正式上傳文件不應只儲存在 emptyDir。

58. startupProbe 用來檢查應用程式初始化。

59. livenessProbe 用來檢查應用程式是否存活。

60. readinessProbe 用來檢查應用程式是否可以提供服務。

61. Running 不等於 Ready。

62. readinessProbe 失敗不會直接重啟 Container。

63. 必要的外部資料庫故障通常適合由 readiness 反映。

64. 所有 FastAPI Pod Not Ready 時， 一般 Service 沒有可用的就緒後端。

65. 修改 ConfigMap 不會直接更新 envFrom 環境變數。

66. 可以使用 rollout restart 重新取得設定。

67. RollingUpdate 透過新舊 ReplicaSet 逐步更新。

68. maxSurge: 1 允許額外建立一個期望副本。

69. maxUnavailable: 0 要求正常更新維持原可用容量。

70. RollingUpdate 不能保證所有情況都完全不中斷。

71. kubectl set image 可以更新 Container Image。

72. Deployment Rollback 主要還原歷史 Pod Template。

73. Deployment Rollback 不會自動還原 PVC 資料。

74. PVC 不具有內建檔案版本控制功能。

75. CronJob 負責定時建立 Job。

76. Job 負責完成指定任務。

77. CronJob 的 Job Template 內可以使用 PVC。

78. successfulJobsHistoryLimit 管理成功 Job 資源。

79. failedJobsHistoryLimit 管理失敗 Job 資源。

80. Job History 不管理實際備份檔案數量。

81. 備份檔案需要額外的 Backup Retention Policy。

82. concurrencyPolicy: Forbid 不是全域互斥鎖。

83. 手動建立 Job 不應假設受到 CronJob Forbid 保護。

84. PVC Pending 需要檢查儲存及排程配置。

85. 重新 Build Image 不會解決 StorageClass 不存在的問題。

86. 已存在的 PVC 與 StatefulSet 有部分不可變更欄位。

87. kubectl get nodes -o wide 可以查看 Node IP。

88. kubectl get pods -o wide 可以查看 Pod IP 與所在 Node。

89. kubectl describe 可以協助查看資源狀態及 Events。

90. 持久化不等於備份。

91. 資料複寫不等於備份。

92. Job 成功不代表備份已經完成實際復原驗證。

93. Kubernetes Controller 負責維持各資源的期望狀態。

94. Kubernetes 不會自行理解應用程式業務邏輯。

95. YAML 結構正確不代表實際服務一定可以正常運作。

96. 正式部署需要確認 Image、網路、DNS、 Storage、權限及應用程式本身。

97. 每個 Resource 的名稱與引用關係必須正確對應。

98. 應用程式設定、流量入口、Pod 身分、 儲存身分是不同的概念。

99. 學會 YAML 後，需要透過實際 Cluster 操作 驗證 Kubernetes 行為。

100. Kubernetes 系統設計的重點不是單獨背欄位， 而是理解整體資源關係。

<a id="s31"></a>

## 十三、最簡單的生活化記憶表

| Kubernetes 元件 | 小學生版理解 |
| --------------------- | ------------------------------ |
| Namespace | 一個部門 |
| Deployment | 持續營業的商店 |
| ReplicaSet | 維持指定員工數量的管理員 |
| Pod | 一間工作室 |
| Container | 工作室裡的員工 |
| ConfigMap | 一般工作設定表 |
| Secret | 需要保護的密碼表 |
| Service | 固定的服務接待入口 |
| ClusterIP | 公司內部固定總機 |
| NodePort | 每棟大樓提供的指定入口 |
| Headless Service | 直接提供員工的聯絡資訊 |
| EndpointSlice | 目前有哪些員工可以接客的名單 |
| StatefulSet | 每個員工有固定編號及置物櫃 |
| PVC | 倉庫空間的申請單 |
| PV | 已分配的儲存空間 |
| StorageClass | 倉庫配置方案 |
| emptyDir | 工作室內的臨時置物空間 |
| volumeMounts | 工作室通往倉庫的入口 |
| Job | 完成一次作業 |
| CronJob | 固定時間安排作業 |
| startupProbe | 是否已完成上班準備 |
| livenessProbe | 員工是否還能正常工作 |
| readinessProbe | 員工是否可以接待客人 |
| RollingUpdate | 新舊員工逐步交接 |
| Rollback | 回到之前的工作規格 |
| Backup | 將重要資料另外保存 |

<a id="s32"></a>

## 十四、最重要的名稱引用記憶方式

**Service 找 Pod：**

~~~text
Service selector
    ↓
Pod metadata.labels
~~~

**Deployment 找 Pod：**

~~~text
Deployment selector.matchLabels
    ↓
Pod Template metadata.labels
~~~

**StatefulSet 網路身分：**

~~~text
StatefulSet serviceName
    ↓
Headless Service metadata.name
~~~

**StatefulSet 儲存：**

~~~text
volumeMounts.name
    ↓
volumeClaimTemplates.metadata.name
~~~

**普通 Volume 掛載：**

~~~text
volumeMounts.name
    ↓
volumes.name
~~~

**PVC 引用：**

~~~text
persistentVolumeClaim.claimName
    ↓
PVC metadata.name
~~~

**ConfigMap 引用：**

~~~text
configMapRef.name
    ↓
ConfigMap metadata.name
~~~

**Secret 引用：**

~~~text
secretRef.name
    ↓
Secret metadata.name
~~~

**指定 Secret Key：**

~~~text
secretKeyRef.name
    ↓
Secret metadata.name
~~~

~~~text
secretKeyRef.key
    ↓
Secret 中的指定 Key
~~~

**指定 ConfigMap Key：**

~~~text
configMapKeyRef.name
    ↓
ConfigMap metadata.name
~~~

~~~text
configMapKeyRef.key
    ↓
ConfigMap data 的指定 Key
~~~

**StorageClass 引用：**

~~~text
PVC storageClassName
    ↓
StorageClass metadata.name
~~~

**資料庫 Hostname：**

~~~text
DB_HOST
    ↓
實際可解析並連線的 Service DNS 或其他主機名稱
~~~

<a id="s33"></a>

## 十五、第一次與第二次評分

| 考核項目 | 滿分 | 第一次 | 第二次 |
| ---------------------------- | ------ | -------- | -------- |
| A. 基礎資源與設定管理 | 15 | 15 | 15 |
| B. PostgreSQL 資料庫部署 | 25 | 25 | 25 |
| C. FastAPI 完整部署 | 25 | 25 | 25 |
| D. PostgreSQL 自動備份 | 15 | 13 | 13 |
| E. 整合觀念與故障排查 | 20 | 11 | 19 |
| 總分 | 100 | 89 | 97 |

**第一次評分：**

89 / 100

第一次批改開頭曾誤寫為 84 分， 後續已修正加總結果為 89 分。

**第二次評分：**

97 / 100

**YAML 撰寫：**

78 / 80

**YAML 得分比例：**

97.5%

**整合觀念與操作：**

19 / 20

**整合觀念得分比例：**

95%

**目前需要修正：**

1. Backup CronJob Volume 名稱不一致。

2. FastAPI Service 內部 URL 誤用 HTTPS。

雖然總分已達 85 分通過門檻，

但本課程要求核心 YAML 與資源引用正確，

因此目前尚未正式完成第二階段。

<a id="s34"></a>

## 十六、最後兩題補考

不需要重寫十份完整 YAML。

只需要回答以下兩題。

### 補考一：Backup Volume 名稱（2 分）

**需求：**

Volume Name：backup-data

PVC Name：backup-pvc

Mount Path：/backup

掛載權限：可讀寫

**請填寫：**

~~~yaml
volumeMounts:
  - name: ?
    mountPath: /backup
    readOnly: false
volumes:
  - name: ?
    persistentVolumeClaim:
      claimName: ?
~~~

**驗收重點：**

volumeMounts.name 與 volumes.name 必須相同。

claimName 必須對應實際 PVC。

### 補考二：FastAPI 存取 URL（1 分）

**已知：**

**worker-1 IP：**

`192.168.1.101`

**Service Name：**

`fastapi-service`

**Service Type：**

`NodePort`

port：80

targetPort：8000

nodePort：30080

本題沒有配置 HTTPS。

**請回答：**

1. 公司電腦透過 worker-1 存取 FastAPI 的完整 URL。

2. 同一 Namespace 的 Pod 透過 FastAPI Service 存取 FastAPI 的完整 URL。

以上兩題是尚未完成的最終驗收。

完整正確答案已於前面的筆記整理中提供。

仍需自行回答，完成本階段的最後確認。

<a id="s35"></a>

## 十七、目前已具備的能力

**已完成的觀念及手寫驗收：**

- Namespace YAML。
- Pod YAML。
- Deployment YAML。
- Labels 與 Selector。
- ClusterIP Service。
- NodePort Service。
- Headless Service。
- ConfigMap。
- Secret。
- env。
- envFrom。
- valueFrom。
- Volume。
- VolumeMount。
- emptyDir。
- hostPath。
- PVC。
- PV。
- StorageClass。
- StatefulSet。
- volumeClaimTemplates。
- Job。
- CronJob。
- DaemonSet。
- startupProbe。
- livenessProbe。
- readinessProbe。
- RollingUpdate。
- Rollback。
- 基礎 kubectl 操作。
- 基礎故障排查。
- 多 Resource YAML 整合。

**尚未實際驗證：**

- Kubernetes Cluster 安裝。
- 多節點 Node Join。
- Container Runtime。
- CNI。
- CoreDNS。
- 真實 NodePort 網路連線。
- PostgreSQL StatefulSet 實際部署。
- FastAPI Image 實際部署。
- StorageClass 動態配置。
- PVC 跨 Node 重新掛載。
- Probe 自動重啟行為。
- RollingUpdate 實際流量中斷情況。
- Backup CronJob 實際執行。
- PostgreSQL Restore。
- GPU 資源配置。
- GPU 多節點調度。

**目前的成績屬於：**

觀念與手寫 YAML 驗收。

不能直接視為已經完成正式環境部署。

<a id="s36"></a>

## 十八、第二階段課程進度

| 題目 | 主題 | 目前狀態 |
| ------ | -------------------------- | ---------------- |
| 1 | YAML 基本結構 | 已完成 |
| 2 | Pod YAML 撰寫 | 已完成 |
| 3 | Deployment YAML 撰寫 | 已完成 |
| 4 | Labels 與 Selector | 已完成 99 分 |
| 5 | Service YAML 撰寫 | 已完成 100 分 |
| 6 | ConfigMap 與 Secret | 已完成 100 分 |
| 7 | Storage 與 StatefulSet | 已完成 100 分 |
| 8 | Job、CronJob、DaemonSet | 已完成 100 分 |
| 9 | Probe 與部署更新機制 | 已完成 100 分 |
| 10 | 完整 FastAPI 部署實戰 | 97 分，待修正 |

**目前正式完成：**

9 / 10 題。

**第二階段完成比例：**

90%。

第 10 題最後兩題修正後， 第二階段即可正式完成。

<a id="s37"></a>

## 十九、整體 Kubernetes 學習 Roadmap

| 階段 | 主題 | 狀態 |
| ------ | ---------------------------- | ----------- |
| 1 | Kubernetes 基礎元件 | 100% |
| 2 | YAML 與 kubectl | 90% |
| 3 | 多節點 Kubernetes Cluster | 尚未開始 |
| 4 | Kubernetes 網路 | 尚未開始 |
| 5 | Storage 與資料管理 | 尚未開始 |
| 6 | GPU 與資源調度 | 尚未開始 |
| 7 | 部署自動化 | 尚未開始 |
| 8 | 監控與故障排查 | 尚未開始 |
| 9 | Production 架構 | 尚未開始 |
| 10 | 完整 GPU RAG 系統 | 尚未開始 |
