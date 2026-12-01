# 贪吃蛇 · Snake Game Diorama

用 Blender 5.2.5 LTS 制作的风格化「贪吃蛇」模型与完整小场景。  
一条盘绕抬头、吐着分叉舌头的圆润玩具蛇，站在 9×9 的棋盘上，周围摆着三颗苹果。

## 成品文件

| 文件 | 说明 |
| --- | --- |
| `snake_game.blend` | 完整场景（蛇、棋盘、苹果、灯光、相机、材质、UV、贴图） |
| `snake_game.glb` | 可选的 glTF 游戏资产导出（不含背景板/灯光/相机；棋盘格已烘焙为贴图） |
| `renders/hero.png` | 1600×1600 主视觉 |
| `renders/closeup.png` | 1600×1600 头部特写 |
| `renders/top.png` | 1600×1600 俯视构图 |
| `renders/glb_preview.png` | GLB 重新导入 Blender 的验证渲染 |
| `validation.json` | 自动校验报告（拓扑、UV、资源、文件大小） |
| `textures/snake_body.png` | 蛇身 UV 皮肤贴图（腹部奶油色与腹甲细纹） |
| `blender/build_snake.py` | 可重复运行的场景生成脚本 |
| `blender/export_glb.py` | 单独刷新 GLB（含烘焙棋盘格） |
| `blender/validate_scene.py` | 场景/拓扑/资源校验脚本 |

## 设计说明

- **造型语言**：圆形与椭圆为主，头部约占可见高度的 1/4，大眼睛、短吻、微笑嘴线、粉色分叉舌头。
- **配色**：祖母绿蛇身 + 奶油腹部；蜂蜜色棋盘边框；浅薄荷/奶油棋盘格；苹果红作为唯一高饱和点缀。
- **身体**：程序化 Catmull-Rom 脊线 + 变半径圆管，带 26 段轻微收腰，形成玩具般的分节感；独立的 UV 皮肤贴图负责腹部奶油色、腹甲细纹与微妙色带。全身保持纯绿色，贴近经典贪吃蛇的视觉符号。
- **场景**：棋盘为圆角厚板 + 9×9 格 + 凸起边框；三颗苹果带果梗和叶片；边缘有草叶、雏菊做点缀。
- **渲染**：Cycles CPU，64 samples，1600×1600，Standard 视图变换，柔和的三点布光 + 无缝影棚背景。

## 重新生成

```powershell
# 预览（720×720，24 samples）
& 'D:\Apps\blender\blender.exe' --background --factory-startup `
  --python 'D:\code\snake\blender\build_snake.py' -- preview

# 最终（1600×1600，64 samples，含 .blend 保存与 .glb 导出）
& 'D:\Apps\blender\blender.exe' --background --factory-startup `
  --python 'D:\code\snake\blender\build_snake.py' -- final
```

脚本会重建整个场景，写入 `snake_game.blend`、三张渲染图，并在最终模式下导出 `snake_game.glb`。

## 场景组织

```
COL_Snake
  SM_SnakeBody, SM_SnakeHead, SM_Eye_L/R, SM_Iris_L/R, SM_Pupil_L/R,
  SM_Tongue, SM_Smile, SM_Nostril_L/R, SM_Cheek_L/R ...
  CTRL_Head (空物体，头部枢轴)
COL_Environment
  SM_Board_Base, SM_Board_Frame, SM_Board_Top, SM_Board_Grid,
  SM_Apple_Hero / Small / Back, SM_GrassTuft_*, SM_Daisy_*, SM_Backdrop
COL_Lights
  LGT_Key, LGT_Fill, LGT_Rim, LGT_Top
COL_Cameras
  CAM_Hero, CTRL_CameraTarget
```

命名遵循 `SM_`（静态网格）、`CTRL_`（控制/枢轴）、`MAT_`（材质）、`TEX_`（贴图）。

## 工具与技能（已自行下载）

本机已安装 **Blender 5.2.5 LTS**（`D:\Apps\blender\blender.exe`），因此无需再下载 Blender 本体。为了后续可复用，额外下载了：

| 工具 | 位置 | 来源 / 许可 |
| --- | --- | --- |
| Blender 技能包（95 个 playbook） | `tools/skills/blender-skills/` | [arjun988/blender-skills](https://github.com/arjun988/blender-skills)，MIT |
| CC Blender Skill（专业建模/渲染技能集） | `tools/skills/cc-blender-skill/` | [RobLe3/cc-blender-skill](https://github.com/RobLe3/cc-blender-skill)，MIT |
| Blender MCP（MCP for Blender） | `tools/blender-mcp/` | [ahujasid/blender-mcp](https://github.com/ahujasid/blender-mcp)，GPL-3.0 |

建模过程参考了技能包中的 **blender-director**（流程编排）、**blender-modeler**（集合/命名/非破坏性修改器）、**stylized-style**（形状语言与配色）等条目。

> MCP 说明：本次实际生产使用 headless Blender Python API 直接生成并渲染，结果可重复、无需 GUI 连接；下载的 MCP 作为后续交互式建模的备用工具保留在 `tools/blender-mcp/`，未改动 DSH 的全局 MCP 配置。MCP 需要 Blender GUI + addon 的本地 socket，适合交互式调整，不适合本次批量渲染流程。

## 校验

运行：

```powershell
& 'D:\Apps\blender\blender.exe' --background --factory-startup `
  --python 'D:\code\snake\blender\validate_scene.py'
```

会输出并写入 `validation.json`：对象/三角面统计、蛇身流形性、UV/材质/贴图检查、GLB 文件大小等。

本次结果摘要：

- 51 个网格对象，71,437 顶点，**142,520 三角面**，21 个材质
- 蛇身：10,882 顶点 / 10,912 面，**0 非流形边、0 边界边、0 游离点**
- 蛇身有 `UVMap`、`MAT_SnakeSkin`，贴图 `TEX_SnakeBody` 已打包（1024×512）
- `snake_game.blend` ≈ 1.01 MB；`snake_game.glb` ≈ 3.80 MB
- 渲染：`hero.png` / `closeup.png` / `top.png` 均为 1600×1600、Cycles 64 samples
- GLB 已重新导入 Blender 验证，见 `renders/glb_preview.png`
