# 联动实验室 DormLinkLab

面向智能宿舍的自动化规则编排 App（HarmonyOS / ArkTS + ArkUI）。学生自行设计"满足条件时执行设备动作"的联动规则，用 Mock 环境数据模拟演练，观察设备联动结果与冲突压制过程，规则与设备状态可持久化恢复。

## 选题与定位

课程期末大作业 **主题三：联动实验室——智能宿舍自动化规则编排 App**（班级自拟作品名 DormLinkLab）。作品重心是 **规则执行与联动反馈**：规则引擎按真实输入计算触发结果、记录执行顺序与被压制动作，而不是静态页面演示。

## 功能一览

| 模块 | 能力 |
| --- | --- |
| 环境模拟 | 温度 / 湿度 / 光照三项可滑杆调节；3 组预置场景（午间闷热 S1、深夜归寝 S2、阴雨自习 S3）一键套用并立即演练 |
| 设备控制 | 4 类设备：主照明灯、排风扇、空调、电动窗帘；支持手动开关与档位滑杆 |
| 规则编排 | 新增 / 删除 / 启停规则；优先级 −10 / +10 调整（0~100）；条件 1~3 个（与关系），动作可选开关或档位 |
| 规则引擎 | 优先级降序执行、同优先级按编号升序；同设备被不同目标抢占时高优先级生效，低优先级记"被压制"并产生冲突条目 |
| 执行记录 | 每步记录触发条件、下发动作、设备前后状态、执行序号与时间；保留最近 30 条 |
| 持久化 | Preferences 保存规则、设备、环境、日志、当前场景；杀进程重启后恢复，并在总览页提示"已恢复 xx:xx 的演练记录" |
| 异常兜底 | 环境数据非法直接中止并报错；规则非法（缺动作、未知设备、优先级越界等）跳过并记入错误列表；存储不可用时降级为内存态并提示 |

## 开发环境

- DevEco Studio 5.0.5（Build 5.0.5.200）
- HarmonyOS SDK API 17（HarmonyOS 5.0.5）
- 语言与框架：ArkTS / ArkUI（Stage 模型，Tabs 单页 + @Builder 组件拆分）
- 构建：hvigor（`assembleHap`），产物 `entry/build/default/outputs/default/entry-default-unsigned.hap`
- 运行设备：本地模拟器 Huawei_Phone（API 17，1260×2720），`hdc tconn 127.0.0.1:5555`
- 测试框架：@ohos/hypium，`entry/src/ohosTest`

## 目录结构

```
entry/src/main/ets/
├── model/Types.ets        # 业务数据模型（环境、设备、规则、执行步骤、冲突、场景）
├── logic/RuleEngine.ets   # 纯函数规则引擎：校验 / 条件判定 / 执行与冲突压制
├── data/Seeds.ets         # 预置设备、环境、5 条规则、3 个场景
├── data/Repo.ets          # Preferences 持久化封装（5 类数据 + 降级处理）
├── pages/Index.ets        # 单页三 Tab（总览 / 规则 / 记录）+ @Builder 卡片
└── entryability/EntryAbility.ets
entry/src/ohosTest/ets/test/
├── RuleEngine.test.ets    # 12 条 hypium 用例（正常 / 边界 / 异常 / 冲突 / 序列化）
└── List.test.ets
docs/软件需求说明书.md
docs/screenshots/          # 真机（模拟器）运行截图
```

## 运行方法

1. DevEco Studio 打开本工程，等待 `oh_modules` 同步完成；
2. 启动模拟器（工具 → 设备管理器 → Huawei_Phone → ▶），或命令行：
   ```
   Emulator.exe -hvd Huawei_Phone -path %LOCALAPPDATA%\Huawei\Emulator\deployed -imageRoot %LOCALAPPDATA%\Huawei\Sdk
   ```
3. 命令行构建（需 JDK 在 PATH 中，否则 PackageHap 阶段报 `spawn java ENOENT`）：
   ```
   set DEVECO_SDK_HOME=C:\Program Files\Huawei\DevEco Studio\sdk
   set PATH=C:\Program Files\Huawei\DevEco Studio\jbr\bin;C:\Program Files\Huawei\DevEco Studio\tools\node;%PATH%
   hvigorw assembleHap --mode module -p product=default -p buildMode=debug --no-daemon
   ```
4. 安装并启动（本机模拟器实测接受未签名 HAP）：
   ```
   hdc -t 127.0.0.1:5555 install -r entry\build\default\outputs\default\entry-default-unsigned.hap
   hdc -t 127.0.0.1:5555 shell aa start -a EntryAbility -b com.example.dormlinklab
   ```

## 自动化测试

构建测试包并执行（12 条用例，全部通过）：

```
hvigorw assembleHap --mode module -p module=entry@ohosTest -p product=default -p buildMode=debug --no-daemon
hdc -t 127.0.0.1:5555 install -r entry\build\default\outputs\ohosTest\entry-ohosTest-unsigned.hap
hdc -t 127.0.0.1:5555 shell aa test -b com.example.dormlinklab -m entry_test -s unittest OpenHarmonyTestRunner -w 120
```

实测输出：`Tests run: 12, Failure: 0, Error: 0, Pass: 12, Ignore: 0`。

| # | 用例 | 类型 | 覆盖点 |
| --- | --- | --- | --- |
| 1 | normal_single_condition_triggers | 正常 | 单条件命中，空调档位置 62 |
| 2 | normal_dual_condition_and_triggers | 正常 | 双条件同时成立触发 |
| 3 | normal_dual_condition_partial_false_not_trigger | 正常 | 双条件部分不成立不触发 |
| 4 | boundary_threshold_equal_triggers | 边界 | 阈值取等（28 >= 28 成立） |
| 5 | boundary_level_clamped_to_max | 边界 | 档位 120 裁剪到 100，-20 裁剪到 0 |
| 6 | boundary_empty_rules_no_change | 边界 | 空规则集不改动设备 |
| 7 | exception_rule_without_action_skipped | 异常 | 缺动作规则被跳过并报错 |
| 8 | exception_unknown_device_reported | 异常 | 未知设备规则报错且不执行 |
| 9 | exception_invalid_env_aborts | 异常 | 环境 NaN 直接中止 |
| 10 | exception_disabled_rule_skipped | 异常 | 停用规则不参与判定 |
| 11 | conflict_higher_priority_wins | 冲突 | 优先级 80 压制 30，档位保持 62 |
| 12 | persistence_rules_round_trip | 持久化 | 规则 JSON 往返后可复现 3 触发 2 冲突 |

## 截图

真机（模拟器）运行截图见 `docs/screenshots/`：

- `01_overview.png` 总览页：环境滑杆、场景胶囊、设备状态
- `02_scenario_run.png` 套用 S1 午间闷热（33℃ / 35% / 820lx）后的联动结果
- `03_rules.png` 规则页：5 条规则的条件、动作、优先级
- `04_logs.png` 记录页：3 步执行、2 处冲突、被压制说明
- `05_restart.png` 杀进程重启后的恢复提示与设备状态

## 已知限制

- 无签名配置（`build-profile.json5` 未设 signingConfigs），产物为 unsigned HAP，仅用于模拟器调试安装；
- Mock 环境，不接入真实硬件与云平台；
- 单页三 Tab，未做多设备同步与用户体系。
