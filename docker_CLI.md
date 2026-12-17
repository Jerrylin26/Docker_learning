# Docker CLI 指令速查

以下範例使用 **PowerShell**，主要以 `nginx` 示範。映像檔（Image，也稱鏡像）是建立容器（Container）的範本。

> 使用前請將 `<容器名稱或 ID>` 等佔位符換成實際值。多行指令末尾的反引號是 PowerShell 續行符號，後面不能有空格。

<details>
<summary>章節導覽</summary>

- [一、下載與建置映像檔](#s1)
- [二、建立與管理容器](#s2)
- [三、資料卷與目錄掛載](#s3)
- [四、推送到 Docker Hub](#s4)
- [五、網路模式與管理](#s5)
- [六、實作自訂網路，連接 MongoDB 與 Mongo Express](#s6)
- [七、使用 Host 網路](#s7)
- [八、使用 Docker Compose 管理多個服務](#s8)
- [九、查看日誌、行程與執行指令](#s9)
- [十、刪除資源](#s10)

</details>

<a id="s1"></a>

## 一、下載與建置映像檔

### 下載與查看

```powershell
# 從 Docker Hub 下載 nginx，也可指定其他 Registry 的完整映像檔名稱
docker pull nginx:latest

# 列出本機映像檔
docker images
```

### 使用 Dockerfile 建置

在含有 `Dockerfile` 的目錄執行下列其中一條指令。`.` 表示以目前目錄作為建置內容的來源，`-t` 用來指定名稱與標籤。

```powershell
docker build .
docker build -t my-nginx:latest .
```

<a id="s2"></a>

## 二、建立與管理容器

### 查看容器

```powershell
# 只列出執行中的容器
docker ps

# 包含已停止的容器
docker ps -a

# 查看指定容器的設定與狀態
docker inspect <容器名稱或 ID>
```

### 建立並啟動

每次執行 `docker run` 都會建立新容器。以下三個範例可分別使用。

```powershell
# 在前景執行
docker run nginx

# 在背景執行
docker run -d nginx

# 將主機的 80 埠對應到容器的 80 埠
docker run -p 80:80 nginx
```

### 分開建立、啟動與停止

`docker run` 的基本流程可理解為 `docker create` 加上 `docker start`。若要再次啟動同一個容器，使用 `docker start` 即可。

```powershell
# 只建立容器
docker create --name web nginx

# 啟動既有容器
docker start web

# 停止容器
docker stop web
```

<a id="s3"></a>

## 三、資料卷與目錄掛載

```powershell
# 建立命名資料卷
docker volume create website-data

# 查看資料卷詳細資訊
docker volume inspect website-data

# 列出所有資料卷
docker volume ls
```

`-v` 的格式為 `來源:容器內路徑`。以下兩種方式都將資料掛載到 Nginx 的網站根目錄。

| 掛載方式 | 來源 | 適用情境 |
|---|---|---|
| 綁定掛載（Bind Mount） | 主機上的目錄 | 直接在 Windows 編輯網站檔案 |
| 命名資料卷（Named Volume） | Docker 管理的資料卷 | 讓不同容器重複使用同一份資料 |

```powershell
# 綁定掛載
docker run -v "C:\Users\jerry\website\html:/usr/share/nginx/html" nginx

# 命名資料卷
docker run -v website-data:/usr/share/nginx/html nginx
```

<a id="s4"></a>

## 四、推送到 Docker Hub

將 `jerrylin1110/docker_test` 換成自己的 `使用者名稱/儲存庫名稱`。

```powershell
# 登入
docker login

# 建置並命名
docker build -t jerrylin1110/docker_test .

# 推送
docker push jerrylin1110/docker_test

# 下載
docker pull jerrylin1110/docker_test
```

<a id="s5"></a>

## 五、網路模式與管理

| 模式 | 網路行為 |
|---|---|
| Bridge | 容器連到虛擬橋接網路，擁有自己的 IP。 |
| Host | 容器共用主機網路，沒有獨立的容器 IP。 |
| None | 只保留迴路介面，無法透過外部網路通訊。 |
| Container | 共用另一個容器的網路命名空間。 |
| 自訂橋接網路 | 同一網路內的容器可透過容器名稱互相連線。 |

```powershell
# 建立自訂網路
docker network create network_test

# 列出所有網路
docker network ls
```

<a id="s6"></a>

## 六、實作自訂網路，連接 MongoDB 與 Mongo Express

兩個容器都加入 `network_test`。瀏覽器透過主機的 8081 埠開啟管理介面，Mongo Express 再透過容器名稱 `test-mongo` 連線到 MongoDB。

```text
瀏覽器 → localhost:8081 → test-mongo-express → test-mongo:27017
                         └──────── network_test ────────┘
```

### 1. 準備網路與密碼

若已在上一節建立 `network_test`，可略過建立網路的指令。請先在目前的 PowerShell 工作階段設定環境變數 `$env:MONGO_PASSWORD`，供兩個容器使用。

```powershell
docker network create network_test
```

### 2. 啟動 MongoDB

MongoDB 只供容器間連線使用，因此省略 `-p`。

```powershell
docker run -d `
    --network network_test `
    --name test-mongo `
    -e MONGO_INITDB_ROOT_USERNAME=jerry `
    -e "MONGO_INITDB_ROOT_PASSWORD=$env:MONGO_PASSWORD" `
    mongo
```

### 3. 啟動 Mongo Express

```powershell
docker run -d `
    --name test-mongo-express `
    --network network_test `
    -p 127.0.0.1:8081:8081 `
    -e ME_CONFIG_MONGODB_ADMINUSERNAME=jerry `
    -e "ME_CONFIG_MONGODB_ADMINPASSWORD=$env:MONGO_PASSWORD" `
    -e ME_CONFIG_MONGODB_SERVER=test-mongo `
    -e ME_CONFIG_MONGODB_AUTH_DATABASE=admin `
    mongo-express
```

開啟 [Mongo Express](http://localhost:8081)。原筆記記錄的網頁登入帳密為 `admin` / `pass`，實際值依映像檔版本與設定而定。這組帳密與 MongoDB 的資料庫帳密分開使用。

### 4. 測試容器間的網路

先從 PowerShell 進入 Mongo Express 容器。

```powershell
docker exec -it test-mongo-express sh
```

若容器內有安裝 `ping`，可執行以下指令測試名稱解析與網路連通性。資料庫登入仍需另外驗證。

```sh
ping test-mongo
```

<a id="s7"></a>

## 七、使用 Host 網路

在支援 Host 網路模式的環境中，可讓 Nginx 直接使用主機網路。

```powershell
# 查看 Windows 主機的 IP
ipconfig

# 使用 Host 網路啟動 Nginx
docker run -d --network host nginx
```

<a id="s8"></a>

## 八、使用 Docker Compose 管理多個服務

將多條 `docker run` 的設定集中寫進 `compose.yaml`，再從設定檔所在目錄管理服務。

```powershell
# 建立並在背景啟動服務
docker compose up -d

# 停止服務，保留容器
docker compose stop

# 再次啟動已停止的容器
docker compose start
```

<a id="s9"></a>

## 九、查看日誌、行程與執行指令

```powershell
# 查看容器日誌
docker logs <容器名稱或 ID>

# 查看容器內執行中的行程
docker top <容器名稱或 ID>

# 在容器內執行一次指令
docker exec <容器名稱或 ID> <指令>

# 進入互動式終端，依容器內提供的 Shell 擇一使用
docker exec -it <容器名稱或 ID> bash
docker exec -it <容器名稱或 ID> sh
```

<a id="s10"></a>

## 十、刪除資源

> **執行前請確認目標。** `docker rm -f` 會強制移除容器，刪除資料卷則會一併移除其中的資料。

```powershell
# 刪除映像檔
docker rmi <映像檔 ID>

# 強制刪除容器
docker rm -f <容器名稱或 ID>

# 刪除資料卷
docker volume rm <資料卷名稱>

# 刪除網路
docker network rm <網路名稱或 ID>

# 停止並移除 Compose 專案的容器與預設網路
docker compose down
```
