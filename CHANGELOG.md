# 荒野驾驶 · 版本记录

[当前进度](PROGRESS.md) · [后续计划](ROADMAP.md)

Git 历史从 [0.16.0 工程导入](https://github.com/zim90live/Wilderness_Driving/commit/772cdcde614bcb847adca7a7bf7dbc03cda8e3bf) 开始。此前记录依据本机 0.9.0 至 0.15.0 源码快照中的版本号、脚本和测试整理。下表给出可核实的阶段变化，版本号不代表已发布 Git 标签。0.9.0 以前没有足够资料逐版还原。

## 0.16.0 · 2026-12-26

### 悬架和轮胎接地

- [前双横臂与后整体桥](physics/links.gd)按悬架行程求解轮心位置和轮轴方向。前轮随行程改变外倾角和横向位置，后桥左右轮保持固定桥长。
- 轮胎接地与受力计算使用变化后的姿态。增加[悬架约束](tests/links.gd)、[落地回稳](tests/settle.gd)和[回放几何](tests/gear_view.gd)测试。
- 回放新增整套悬架、前桥、后桥三个检视角度，可查看左右轮行程差达到峰值时的机构位置。见[前桥](docs/front.png)和[后桥](docs/beam.png)。

### 碰撞修正

左右侧滑撞上矮墙时，侧护杠原有的斜面碰撞体会使车身上跳。将边缘改为与模型一致的 27 mm 圆角，保留原测试上限。高墙和矮墙各 16 个用例通过，详见[阶段验收记录](PROGRESS.md)。

## 早期工程快照

| 版本 | 阶段变化 | 对应实现或测试 |
| --- | --- | --- |
| 0.15.0 | 驾驶位视点跟随、减速前倾、视线稳定与镜头遮挡检查 | [头部运动](vehicle/head_rig.gd) · [驾驶位对比](tests/cabin.gd) |
| 0.14.0 | 胎面发热、冷却和胎压变化，增加不同温度下的制动对照 | [轮胎热模型](physics/tyre_heat.gd) · [响应测试](tests/tyre_response.gd) |
| 0.13.0 | 传动轴扭转、收油再加速和松刹响应，检查传动系统能量与离合器滑磨功 | [轴系](physics/shaft.gd) · [再加速](tests/tip_in.gd) |
| 0.12.0 | 底盘与车桥接触、越脊托底、石脊选线与绞盘救援测试 | [底盘](physics/underbody.gd) · [石脊](tests/rock_lane.gd) |
| 0.11.0 | 岩层、山脊与植被生成，加入行车视线与林区性能测试 | [岩体](world/formation.gd) · [视线](tests/sightline.gd) |
| 0.10.0 | 转向机构、鼠标驾驶和启动加载界面 | [转向](physics/rack.gd) · [鼠标输入](vehicle/pointer.gd) |
| 0.9.0 | 最早可核实的快照已包含动力、离合、制动盘、轮胎、稳定辅助、泥地、水和绞盘模块 | [动力系统](physics/powertrain.gd) · [地面](physics/ground.gd) |
