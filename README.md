
# 🐳 Docker 指令與示範筆記

> **鏡像 (Image)**：可重複使用的應用模板  
> **容器 (Container)**：由鏡像建立的運行實體  
> **nginx**: 只是用來示範的image 
>
> **範例使用 nginx、mongo、mongo-express 示範**



---

# <img src="5.ico" alt="icon" width="32" height="32"> _Image_

## docker pull:

	#從 Docker Hub（或其他 registry）下載映像檔（image）
	docker pull nginx:latest


## docker images:

	#查看下載的image
	docker images

	#查看 docker狀態
	docker inspect [container ID]


## docker build 參數介紹:
\# 通常配合 Dockerfile 執行建立 image 

	#建立 image檔
	docker build

	#-t 命名image檔
	docker build -t [image Name]


---

# 🗼 _Container_

## docker ps 參數介紹

	#查看正在運行的container
	docker ps

	#-a 看見所有被建立的container 包括被stop的
	docker ps -a


## docker run 參數介紹:
\# run 每次都會創建一個新的 container，並執行該 container

	#鏡像製作容器
	docker run nginx

	#cmd不顯示 只在後台跑 (會一直跑)
	docker run -d nginx

	#宿主機:容器 端口映射
	docker run -p 80:80 nginx


## docker create 參數介紹:
\# run = create + start
	
	#創建 container
	docker create ...


## docker start/stop 參數介紹:

	#重啟 container
	docker start [container ID]

	#關閉 container
	docker stop [container ID]

---


# 🎧 _volume_

## docker volume 參數介紹:

	#建立掛載資料volume
	docker volume create [Name]

	#查看掛載資料volume
	docker volume inspect [Name]

	#查看所有掛載資料volume
	docker volume list


## 掛載資料

	#宿主機:容器 目錄綁定 (綁定掛載)
	docker run -v C:\Users\jerry\website\html:/usr/share/nginx/html nginx

	#宿主機:容器 目錄綁定 (命名掛載)
	docker run -v [Name]:/usr/share/nginx/html nginx
---




# 🧪 _發送到 Docker Hub_

	
    #登入到 Docker Hub
    docker login

    #建立 image (使用者名稱)
    docker build -t jerrylin1110/docker_test .

    #發送
    docker push jerrylin1110/docker_test   

    #下載
    docker pull jerrylin1110/docker_test

---


# 🚪 _Network 模式_

	
	1. Bridge 模式: 每個 container 都在一個虛擬網路（bridge）裡，有自己的 IP。


	2. Host 模式: container 共用主機的網路介面，沒有自己的虛擬 IP。


	3. None 模式: 完全沒有網路介面，像被拔掉網線的電腦。


	4. Container 模式: 共用另一個容器的 network namespace。

	
	5. 自訂network 模式: 自己建立一個 network。


	#建立 network
	docker network create network_test

	#查詢所有 network
	docker network list

---



# ☯︎ _自建 Docker 網絡 (自訂network 模式)_
\# 目的: 示範整合2個獨立 container 

	#建立 network (預計要使用的子網絡,以利分離其餘container)
	docker network create network_test
	
	#啟動 container 1 (這裡是mongo)   !!!刻意不要端口映射
	docker run -d `
    	--network network_test `
    	--name test-mongo `
    	-e MONGO_INITDB_ROOT_USERNAME=jerry `
    	-e MONGO_INITDB_ROOT_PASSWORD=lccJerry1 `
    	mongo

	#啟動 container 2 (這裡是mongo client端) !!!同一個network能夠互通 加入唯一端口映射
	docker run -d `
  	    --name test-mongo-express `
  	    --network network_test `
  	    -p 8081:8081 `
  	    -e ME_CONFIG_MONGODB_ADMINUSERNAME=jerry `
  	    -e ME_CONFIG_MONGODB_ADMINPASSWORD=lccJerry1 `
  	    -e ME_CONFIG_MONGODB_SERVER=test-mongo `
	    -e ME_CONFIG_MONGODB_AUTH_DATABASE=admin `
  	    mongo-express


	#登入 mongo_express 預設帳密: admin/pass

	#測試網路可達性

		1. 先進入 mongo-express 互動式終端
		docker exec -it test-mongo-express bash

		2. 再測試
		ping test-mongo


---


# 🏖️ _network: host_

	#先找到服務器IP位置
	ipconfig

	#再指定 --network 模式
	docker run -d --network host nginx 

---


# 🍙 _compose_
\# yaml => 一堆docker run 變成設定檔

	#執行
	docker compose -d up

	#停止yaml containers
	docker compose stop

	#重啟yaml containers
	docker compose start

---


# 🥖 _其他_

## docker logs 參數介紹:
	
	#查看日誌
	docker logs [container ID]


## docker top 參數介紹:

	#查看容器內進程
	docker top [container ID]


## docker exec 參數介紹:
\# 執行linux 指令

	#單次指令
	docker exec [container ID] [command]

	#進入linux 終端, container內部
	docker exec -it [container ID] bash/sh


## 刪除:
	#刪除image檔
	docker rmi [Image ID]

	#刪除容器
	docker rm -f [container ID]

	#刪除volume
	docker volume rm [volume Name]

	#刪除network
	docker network rm [network ID]

	#刪除yaml container
	docker compose -d down


