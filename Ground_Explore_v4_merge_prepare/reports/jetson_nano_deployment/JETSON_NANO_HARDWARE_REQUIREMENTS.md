# Jetson Nano Hardware Requirements

This list assumes LiDAR and stereo camera are already installed, but their exact models, interfaces, drivers, topics, and frame IDs still need confirmation.

| category | required_item | current_status | why_needed | interface | priority | notes |
| --- | --- | --- | --- | --- | --- | --- |
| Compute | Jetson Nano board | Present or planned | Runs ROS2 Humble drivers and possibly planning | GPIO, USB, CSI, Ethernet, Wi-Fi via adapter | P0 | Confirm RAM model, storage, power mode, thermal state. |
| Power | Stable 5V high-current Jetson supply | Unknown | Prevent brownout and USB dropout | Barrel jack or known stable supply | P0 | Do not rely on weak USB power for robot operation. |
| Power | Motor power isolated from Jetson power | Unknown | Prevent motor noise/reset from affecting compute | Separate regulator/rail | P0 | Use a deliberate common-ground strategy. |
| Power | Common ground strategy | Unknown | Required for reliable serial/CAN/logic signals | GND between controller and Jetson where required | P0 | Avoid unsafe ground loops; follow motor-controller docs. |
| Storage | High-speed 64GB or 128GB SD/storage | Unknown | Holds workspace, logs, maps, bags, and diagnostics | microSD or external storage | P1 | Avoid filling rootfs during experiments. |
| LiDAR | Real 2D LiDAR model | Installed, model unknown | Required for 2D SLAM/Nav2 obstacle layer | USB, serial, or Ethernet | P0 | Need model, baud/IP, scan range, rate, and ROS2 Humble driver. |
| LiDAR | LiDAR mounting | Unknown | Defines static TF and scan quality | Mechanical | P0 | Need height, yaw alignment, pitch/roll, field of view, blind zones. |
| LiDAR | LiDAR topic and frame_id | Unknown | Required by SLAM/Nav2 | `/scan`, `laser` | P0 | Stable frequency >=5Hz, recommended >=10Hz. |
| Stereo | Stereo camera model | Installed, model unknown | Optional perception/depth; useful for recording | USB or CSI | P1 | First 2D Nav2 stage can rely only on 2D LiDAR. |
| Stereo | Camera topics and calibration | Unknown | Required for depth/pointcloud use | image, camera_info, depth, points | P1 | Jetson Nano may struggle with stereo depth plus SLAM/Nav2. |
| Base | Base controller | Unknown | Converts safe velocity command into motor actuation | Serial, CAN, USB, Ethernet | P0 | Must confirm ROS2 base driver and command timeout. |
| Base | Encoder feedback | Unknown | Provides wheel odom | Motor controller or MCU | P0 | `/odom` should be stable, recommended >=20Hz. |
| State | IMU | Unknown | Helps odom stability and localization | I2C, serial, USB | P1 | Strongly recommended with `robot_localization`. |
| Safety | Hardware emergency stop button | Unknown | Physical motor power/control cut | Direct motor power/control line | P0 | Required before any ground motion. |
| Safety | Software emergency stop channel | Unknown | Stops command stream from ROS side | ROS2 service/topic/node | P0 | V8.18 simulation estop is not a hardware estop. |
| Safety | cmd_vel mux or safety filter | Unknown | Prevents raw Nav2 command from reaching motors | ROS2 node | P0 | Required between `/cmd_vel_nav` and base driver. |
| Safety | Deadman switch | Unknown | Stops robot on operator silence or node failure | joystick/key/service/heartbeat | P0 | Must be validated before autonomy. |
| Safety | Near obstacle protection | Unknown | Stops at close obstacles independent of planner | bumper, ultrasonic, collision monitor, LiDAR stop | P0 | Use conservative stop distance for first tests. |
| Network | Wireless or wired network | Unknown | SSH, DDS, remote RViz, log collection | Ethernet or Wi-Fi | P0 | Prefer fixed IP; verify bidirectional ping. |
| Network | Router or local LAN | Unknown | Stable DDS and host-Jetson comms | LAN | P1 | Avoid public/unstable networks for tests. |
| Test site | Low-speed test area | Unknown | Reduces collision risk | Indoor clear floor | P0 | Start with wheels raised, then short clear path. |
| Thermal | Cooling fan/heatsink | Unknown | Sustains CPU load | Fan/header | P1 | Monitor `tegrastats`. |
| Power telemetry | Battery voltage monitor | Unknown | Prevent undervoltage and unsafe shutdown | MCU/driver topic | P1 | Add warning and stop behavior for low voltage. |
| Debug | HDMI/keyboard/mouse or remote desktop | Unknown | Recovery/debug when SSH fails | HDMI/USB/VNC | P2 | SSH is enough for normal operation; local access helps rescue. |

