# MuJoCo_ROS2_sample
English | [日本語](README-ja.md)

## Overview
![A diffbot driven between obstacles, with its LiDAR scan and camera picture](doc/drive.gif)

A sample workspace for [mujoco_ros2_sim](https://github.com/hijimasa/mujoco_ros2_sim), a MuJoCo
simulator for ROS 2. It drives a differential-drive robot (diffbot) through ros2_control and
lets you try its LiDAR, cameras, magnetic line sensor and GNSS receiver.

The URDFs of the robot and of the props are those of
[Unity_ROS2_sample](https://github.com/REACT-ROBOT/Unity_ROS2_sample). mujoco_ros2_sim speaks
the same topics and services as Unity_ROS2_Robot_Simulator, so this is that sample with the
simulator replaced: no Unity, no simulator binary to download, no TCP connector.

## Requirements
- ROS 2 Humble (Ubuntu 22.04); with Docker everything stays in the container
- A network connection at build time (the MuJoCo 4.2.0 release, the V-HACD header and the
  GLFW sources are downloaded)

`./build-docker-image.bash jazzy` builds a Jazzy image, but mujoco_ros2_sim has only been
checked on Humble.

## Installation
1. Clone this repository with its submodules:
```
git clone --recursive https://github.com/hijimasa/MuJoCo_ROS2_sample.git
```
In an existing clone, run `git submodule update --init --recursive`.

2. Build the Docker image.
```
cd MuJoCo_ROS2_sample/docker
./build-docker-image.bash
```

3. Run the Docker container (its name is `ros-humble-mujoco-sample`).
```
./run-docker-container.bash
```

4. Build the ROS 2 packages (do not use `--symlink-install`).
```
colcon build
source install/setup.bash
```

Without Docker, `colcon_ws` builds as it is on a host with ROS 2 Humble (the apt packages it
needs are listed in [docker/dockerfile](docker/dockerfile)).

## Usage
1. Start the simulator. It is ready when it prints `mujoco_sim ready`. Leave `--gui` out if
   you do not want the window.
```
./scripts/run_mujoco_sim.sh --gui
```

2. From another terminal, spawn the robot.
```
docker exec -it ros-humble-mujoco-sample /bin/bash
```
```
ros2 launch mujoco_diffbot_sim diffbot_spawn.launch.py
```

3. From another terminal, run teleop_twist_keyboard.
```
docker exec -it ros-humble-mujoco-sample /bin/bash
```
```
ros2 run teleop_twist_keyboard teleop_twist_keyboard
```

The simulation runs from the start. To start it paused, use `run_mujoco_sim.sh --paused` and
then `./scripts/start_sim.sh` (`pause_sim.sh` and `stop_sim.sh` are there too; `stop_sim.sh`
removes what was spawned).

The window's controls (the mouse for the view, `Space` to pause, `Tab` to follow another
robot, ...) are in the README of
[mujoco_ros2_sim_gui](https://github.com/hijimasa/mujoco_ros2_sim/tree/main/mujoco_ros2_sim_gui).

## Trying the sensors

With the three terminals of [Usage](#usage) running, put a prop into the world from another
terminal. The props are in `sim_props_description`; each is a URDF entity, so it is listed by
`get_entities` and removed by `delete_entity`.

### Obstacles for the LiDAR and the camera

```
ros2 launch sim_props_description spawn_prop.launch.py prop:=obstacles
```

Coloured boxes and pillars around the starting point: something for `/diffbot/lidar_link/scan`
and `/diffbot/camera_link/image_raw` to see, and to drive around. (The animation at the top of
this page is this prop.)

### Objects the LiDAR sees and the robot does not hit

![The robot drives through weeds that its LiDAR sees](doc/weeds.gif)

```
ros2 launch sim_props_description spawn_prop.launch.py prop:=weeds
```

Weeds taller than the diffbot's scan plane grow 1.5 to 4 m ahead. Drive into them:
`/diffbot/lidar_link/scan` shows returns at their distance, and the robot passes through.
They are shapes with `<collision_material><sensor_only value="true"/>`: the sensors' rays hit
them, contacts do not.

### Magnetic line sensor

![The robot follows a magnetic tape](doc/magnetic.gif)

```
ros2 launch sim_props_description spawn_prop.launch.py prop:=magnetic_course
ros2 run mujoco_diffbot_sim magnetic_line_follower
```

The course is an oval of magnetic tape, about 21 m round, with three markers beside it.
`magnetic_line_follower` feeds the reported lateral offset into a proportional controller and
logs each marker it passes.

```
ros2 topic echo /diffbot/magnetic_guide_link/magnetic_guide
```

`position` is the tape's lateral position [m], positive to the robot's left. The tape is a thin
box with `<collision_material><magnetic_tape polarity="track|marker"/>`, and can be driven
over. How to make a course of your own is in
[sim_props_description](colcon_ws/src/sim_props_description/README.md) (Japanese).

### GNSS in an urban canyon

![The fix degrades as the robot drives between buildings](doc/gnss.gif)

```
ros2 launch sim_props_description spawn_prop.launch.py prop:=gnss_canyon
```

Buildings line a street 4 m wide from x=4 to x=26. Driving along it, blocked satellites drop
out of the solution and reflected ones enter it with their detour, and the grade of the fix
falls (RTK Fix, Float, single).

```
ros2 topic echo /diffbot/gnss_antenna_link/extended_fix --field status
```

`GPSStatus.status` tells an RTK Fix (19) from a Float (20). `/diffbot/gnss_antenna_link/fix`
is a `NavSatFix`, and `/diffbot/gnss_antenna_link/nmea` carries GGA / RMC sentences for an
NMEA driver. For 8 seconds after the spawn the fix is an RTK Float even under an open sky
(the carrier locks are counted).

## Servo model demo

![An ideal servo and a cheap one given the same command](doc/servo.gif)

A cheap servo's gear friction and backlash (`<servo_model>` in the URDF) beside an ideal servo:

```
ros2 launch servo_demo_description servo_demo_spawn.launch.py
```

See [servo_demo_description](colcon_ws/src/servo_demo_description/README.md) (Japanese).

## Differences from Unity_ROS2_sample
- The simulator is one node (`mujoco_sim_node`); there is no TCP connector (ROS-TCP-Endpoint).
- Time runs from the start (the Unity simulator starts stopped).
- The fixed-wing aircraft (aerodynamics) and the biped (KHR3) samples are not here.
  mujoco_ros2_sim has no aerodynamic or hydrodynamic forces.
- The physics engines differ, so details such as how friction is combined do not match (see
  "Unity シミュレータとの違い" in the README of
  [mujoco_ros2_sim_core](https://github.com/hijimasa/mujoco_ros2_sim/tree/main/mujoco_ros2_sim_core)).

## License
The repository is under the Apache License 2.0 ([LICENSE](LICENSE)). Each package states its
license in its `package.xml`. What was taken from Unity_ROS2_sample is listed in
[NOTICE](NOTICE).
