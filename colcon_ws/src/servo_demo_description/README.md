# servo_demo_description

サーボモータモデル（Stribeck 摩擦 + バックラッシ、URDF の `<servo_model>`）のデモ。
[Unity_ROS2_sample](https://github.com/REACT-ROBOT/Unity_ROS2_sample) の同名のパッケージと同じロボットで、
mujoco_ros2_sim は同じ式でモデルを計算する。

固定スタンドに 2 個のサーボ + 振り子アームを並べ、同じ指令を与えて比較する。
アームは q=0 で真下 (重力平衡) を向き、振り子のように左右へ振れる。

- **青 (ideal_joint)** : 理想的な位置サーボ (素の xDrive、臨界減衰)
- **赤 (cheap_joint)** : SG90 のような安物サーボ (`<servo_model>` 適用)
  - ステップ指令でオーバーシュート + リンギング
  - 低速移動でスティックスリップ (固着 → breakaway ジャンプ)
  - バックラッシ (全幅 0.09 rad) による荷重側フランクへの張り付きと
    真下通過時のギャップ横断、指令反転時のガタ

## 使い方

シミュレータ（`./scripts/run_mujoco_sim.sh`）を起動した後:

```bash
ros2 launch servo_demo_description servo_demo_spawn.launch.py
```

`servo_demo_commander.py` が「ステップ → ステップ → 低速スイープ → 低速スイープ → 原点」
を繰り返し送信する。Unity シミュレータでの実測（バックラッシのヒステリシス、スティックスリップ）の図は
Unity_ROS2_sample のパッケージの README にある。

## servo_model の記述 (robot 直下)

```xml
<servo_model joint="cheap_joint">
  <motor p_gain="4.0" d_gain="0.02" torque_limit="0.18" inertia="2e-3"/>
  <friction static="0.06" dynamic="0.015" stribeck_velocity="0.1" viscous="0.08"/>
  <backlash width="0.09" stiffness="2.0" damping="0.5"/>
</servo_model>
```

| 要素/属性 | 意味 | 単位 |
|---|---|---|
| motor/p_gain, d_gain | サーボ内部 PD ゲイン (省略時は joint の `<drive>` 値) | N·m/rad, N·m/(rad/s) |
| motor/torque_limit | モータトルク上限 (SG90 のストール 1.8 kgf·cm ≈ 0.18) | N·m |
| motor/inertia | ギヤ比換算のロータ慣性 | kg·m² |
| friction/static, dynamic | 静止摩擦 (breakaway) / クーロン摩擦 | N·m |
| friction/stribeck_velocity | Stribeck ピークの減衰速度 | rad/s |
| friction/viscous | 粘性摩擦。無負荷速度 ≈ torque_limit / viscous の近似にもなる | N·m/(rad/s) |
| backlash/width | バックラッシ全幅 (デッドバンド) | rad |
| backlash/stiffness, damping | 伝達系 (ギヤ) 剛性・減衰 | N·m/rad, N·m/(rad/s) |

## チューニングの目安

- **オーバーシュート/リンギング**: `d_gain` を下げると増える。到達時の運動量は
  粘性で頭打ちされた速度で決まるため、`viscous` を下げると突入が激しくなる
- **スティックスリップ**: 振幅 ≈ (static − dynamic) / K_series、
  K_series = 1/(1/p_gain + 1/stiffness)。`static` を上げるか `p_gain` を
  下げると顕著になる
- **バックラッシ**: `width` がそのままフランク間ギャップになる。強い摩擦の
  ジャダーはギャップを均してヒステリシスを痩せさせる (実機同様)

## 注意

- URDF の `<limit effort>` と `<drive stiffness/damping>` は Unity シミュレータの単位（SI 値の 180/π 倍）で
  書いてある（URDF 内コメント参照）。mujoco_ros2_sim は同じ URDF をそのまま読めるよう、同じ換算をする。
- 位置サーボの関節（青）は `<drive>` の剛性・減衰の柔らかいサーボとして動く。
