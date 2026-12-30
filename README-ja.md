# MuJoCo_ROS2_sample
[English](README.md) | 日本語

## 概要
![障害物のあいだを走る diffbot と、その LiDAR のスキャン・カメラ画像](doc/drive.gif)

[mujoco_ros2_sim](https://github.com/hijimasa/mujoco_ros2_sim)（MuJoCo を ROS 2 につなぐシミュレータ）を動かしてみるための
サンプルです。差動二輪ロボット（diffbot）を ros2_control で走らせ、LiDAR・カメラ・磁気ラインセンサ・GNSS 受信機を試せます。

ロボットや置物の URDF は [Unity_ROS2_sample](https://github.com/REACT-ROBOT/Unity_ROS2_sample) と同じものです。
mujoco_ros2_sim は Unity_ROS2_Robot_Simulator と同じトピック・サービスを出すので、シミュレータだけを入れ替えた形になっています。
Unity も、シミュレータのバイナリのダウンロードも、TCP コネクタも要りません。

## 前提条件
- ROS 2 Humble（Ubuntu 22.04）。Docker を使えばコンテナ内で完結します
- ビルド時にネットワーク（MuJoCo 4.2.0 の配布物、V-HACD のヘッダ、GLFW のソースを取りに行きます）

Jazzy は `./build-docker-image.bash jazzy` でイメージを作れますが、mujoco_ros2_sim を確かめたのは Humble だけです。

## インストール方法
1. このリポジトリをサブモジュールごとクローンします：
```
git clone --recursive https://github.com/hijimasa/MuJoCo_ROS2_sample.git
```
クローン済みのものは `git submodule update --init --recursive` を実行してください。

2. Docker イメージを作成します。
```
cd MuJoCo_ROS2_sample/docker
./build-docker-image.bash
```

3. Docker コンテナを実行します。
```
./run-docker-container.bash
```
コンテナ名は `ros-humble-mujoco-sample` です。

4. ROS 2 パッケージをビルドします（`--symlink-install` は使わないでください）。
```
colcon build
source install/setup.bash
```

Docker を使わず、ホストの ROS 2 Humble で `colcon_ws` をそのままビルドしても動きます
（必要な apt パッケージは [docker/dockerfile](docker/dockerfile) を見てください）。

## 使用方法
1. シミュレータを起動します。`mujoco_sim ready` と出たら準備完了です。窓が要らなければ `--gui` を外します。
```
./scripts/run_mujoco_sim.sh --gui
```

2. 別のターミナルからロボットをスポーンさせます。
```
docker exec -it ros-humble-mujoco-sample /bin/bash
```
```
ros2 launch mujoco_diffbot_sim diffbot_spawn.launch.py
```

3. 別のターミナルから teleop_twist_keyboard を実行します。
```
docker exec -it ros-humble-mujoco-sample /bin/bash
```
```
ros2 run teleop_twist_keyboard teleop_twist_keyboard
```

シミュレーションは起動直後から進みます。止めて始めたいときは `run_mujoco_sim.sh --paused` で起動し、
`./scripts/start_sim.sh` で進めます（`pause_sim.sh`・`stop_sim.sh` もあります。`stop_sim.sh` はスポーンしたものを消します）。

窓の操作（マウスで視点、`Space` で一時停止、`Tab` で追うロボットの切り替えなど）は
[mujoco_ros2_sim_gui](https://github.com/hijimasa/mujoco_ros2_sim/tree/main/mujoco_ros2_sim_gui) の README にあります。

## センサを試す

[使用方法](#使用方法) の 3 つの端末を立ち上げてから、別の端末で置物（prop）を置きます。prop は
`sim_props_description` にあり、どれも URDF エンティティなので `get_entities` に並び、`delete_entity` で消せます。

### LiDAR とカメラに映る障害物

```
ros2 launch sim_props_description spawn_prop.launch.py prop:=obstacles
```

スポーン位置のまわりに、色の付いた箱と柱が並びます。`/diffbot/lidar_link/scan` と
`/diffbot/camera_link/image_raw` に映り、そのあいだを走れます（このページの最初の動画がこの置物です）。

### LiDAR には映るが、ぶつからない物体

![LiDAR に映る草の中をロボットが通り抜ける](doc/weeds.gif)

```
ros2 launch sim_props_description spawn_prop.launch.py prop:=weeds
```

スポーン位置の 1.5〜4 m 先に、diffbot の LiDAR のスキャン面より高い草が生えます。`teleop_twist_keyboard` で
突っ込んでみてください。`/diffbot/lidar_link/scan` には実際の距離で返りが立つのに、ロボットはそのまま通り抜けます。

すり抜けの正体は `<collision_material><sensor_only value="true"/>` で、その形状はセンサの光線にだけ当たり、接触には入りません。

### 磁気ラインセンサ

![磁気テープを追って走る](doc/magnetic.gif)

```
ros2 launch sim_props_description spawn_prop.launch.py prop:=magnetic_course
ros2 run mujoco_diffbot_sim magnetic_line_follower
```

コースは 1 周 約 21 m の楕円の磁気テープで、脇にマーカが 3 箇所あります。`magnetic_line_follower` は報告された横ずれを
そのまま比例制御に入れるだけのノードで、マーカを通過するたびにログに出します。

```
ros2 topic echo /diffbot/magnetic_guide_link/magnetic_guide
```

`position` はテープの横位置 [m] で、ロボットから見て左が正です。テープは薄い box に
`<collision_material><magnetic_tape polarity="track|marker"/>` を付けたもので、踏んで走れます。自分のコースの作り方は
[sim_props_description](colcon_ws/src/sim_props_description/README.md) を参照してください。

### ビル街での GNSS

![ビルのあいだで測位の等級が落ちる](doc/gnss.gif)

```
ros2 launch sim_props_description spawn_prop.launch.py prop:=gnss_canyon
```

x=4 から x=26 まで、幅 4 m の街路に沿ってビルが建ちます。そのまま走ると、遮られた衛星が解から抜け、反射してきた衛星が
回り道の分だけ伸びた行程を持ったまま解に入り、測位の等級（RTK Fix → Float → 単独測位）が落ちていきます。

```
ros2 topic echo /diffbot/gnss_antenna_link/extended_fix --field status
```

`GPSStatus.status` は RTK Fix（19）と Float（20）を区別できます。`/diffbot/gnss_antenna_link/fix` は `NavSatFix`、
`/diffbot/gnss_antenna_link/nmea` には GGA / RMC が流れるので、NMEA ドライバをそのまま向けられます。
スポーンしてから 8 秒は、開けた場所でも RTK Float です（搬送波のロックを数えているため）。

## サーボモデルのデモ

![理想的なサーボと安いサーボに同じ指令を与える](doc/servo.gif)

安いサーボのギアの摩擦とバックラッシ（URDF の `<servo_model>`）を、理想的なサーボと並べて見るデモです。

```
ros2 launch servo_demo_description servo_demo_spawn.launch.py
```

詳しくは [servo_demo_description](colcon_ws/src/servo_demo_description/README.md) を参照してください。

## Unity_ROS2_sample との違い
- シミュレータは 1 つのノード（`mujoco_sim_node`）で、TCP コネクタ（ROS-TCP-Endpoint）は要りません。
- 起動直後から時間が進みます（Unity は止まった状態で起動します）。
- 固定翼機（空気力）と二足歩行ロボット（KHR3）のサンプルは入っていません。mujoco_ros2_sim に空気力・水の力はありません。
- 物理エンジンが違うので、摩擦の合成など細かい挙動は一致しません
  （[mujoco_ros2_sim_core の README](https://github.com/hijimasa/mujoco_ros2_sim/tree/main/mujoco_ros2_sim_core) の「Unity シミュレータとの違い」）。

## ライセンス
リポジトリは Apache License 2.0 です（[LICENSE](LICENSE)）。各パッケージのライセンスはそれぞれの `package.xml` にあります。
Unity_ROS2_sample から持ってきたものは [NOTICE](NOTICE) に書いてあります。
