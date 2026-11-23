# 自媒体经营日记

离线的创作者经营。给自己起名。房间里目前只有已有的女性分层形象。做作品、出门，用每天实际到账的观看收入交租还贷。没有账号、广告或联网。

当前可玩场景是 `scenes/play.tscn`。同一系列共享一份旧观众预算，曝光从发布后的下一个完整日开始，不是三天 70/20/10。旧的 `CareerSim` 和 `DiarySim` 还在仓库里，主循环是 `AccountSim`。男性姿态、团队和买房不在这一版。

## 引擎

请使用 **Godot 4.7.2 stable**。

- 发布说明：<https://godotengine.org/article/maintenance-release-godot-4-7-2/>
- 下载：<https://godotengine.org/download/archive/4.7.2-stable/>

## 运行

用 Godot 打开本目录的 `project.godot`，按 F5。

```bash
godot --path .
```

窗口默认 1280×720，也可以开成 844×390 的横屏。房间是固定镜头的分层图。休息、阅读、创作、出门不用悬停才能点；窄屏时这四个按钮排在屏幕底部。

## 一轮里能做什么

- 电脑：接着做已有系列，或在条件满足后接受一次可以拒绝的新尝试。做满三段再发布，不必选题、写正文或剪视频。曝光从第二天开始。同一系列共用一份旧观众预算。
- 出门：城市里进公园、电影院、商场、图书馆或健身房。健身房只选套餐。商场可以买吃的、换床和书架、买录音设备，或换到更好的出租屋。买房只标了参考价，不能付款。
- 换租会把地板换成更暖的颜色，并把床和书架挪开一点。已经计提的房租不会清掉。
- 每 7 天结束交一次租。贷款每 14 天一笔。付不起就结束，现金不会变成负数。
- 菜单里有 8 个手动槽，另有一个每日自动档。失败时自动档停在失败这一下。

需求和本版相对基线的纠正写在 [docs/需求基线.md](docs/需求基线.md)。

## 画面

可玩的房间层在 `assets/room2d/`，城市和公园在 `assets/world/`。旧的 Blender 层还留在 `assets/room/layers/`，主场景不用它们。

## 测试

```bash
godot --headless --path . res://tests/test_runner.tscn
```

最后应看到 `FAILURES 0`。测试里会故意喂损坏存档，中途出现 JSON 报错是预期的。点一遍界面：

```bash
godot --path . res://tests/playthrough.tscn -- --shots /tmp/srdld-shots
godot --path . res://tests/playthrough.tscn -- --shots /tmp/srdld-shots --small
```

## 导出

安装与 4.7.2 stable 对应的导出模板后：

```bash
mkdir -p builds/windows builds/linux
godot --headless --path . --export-release "Windows Desktop" builds/windows/srdld.exe
godot --headless --path . --export-release "Linux" builds/linux/srdld.x86_64
```

`export_presets.cfg` 没有签名。Windows 优先。

## 已知限制

- 只有女性的站立和坐电脑两套图层。没有男性、躺下、阅读或走路的新姿态。选「男」会标明还没画好，不能开局。
- 桌沿仍可能看见细线残留。键盘上的手已经去掉。
- 公园背景里画着一个人，游戏不再叠第二个人。电影院、商场、健身房、图书馆是从城市图裁出来的，不是独立分层场景。
- 更好的床是同一张床换成蓝绿色毯子。换租是更暖的地板，并把床和书架挪开。植物没有干净的单层，所以这项购买只记账，不往房间里贴残图。
- `data/r02_balance.json` 里的收入是建议值，没有试玩调平。只休息大约第 29 日还不起账；一直做作品可以活过四周。
- 没有团队、合作约、买房、联网。844×390 只在桌面窗口里看过，没有真机。网页导出没有做。
