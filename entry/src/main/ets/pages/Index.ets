import { common } from '@kit.AbilityKit';
import { promptAction } from '@kit.ArkUI';
import {
  AutoRule,
  ConflictInfo,
  DeviceChange,
  DeviceState,
  EnvData,
  EvalResult,
  ExecStep,
  RuleAction,
  RuleCondition,
  Scenario
} from '../model/Types';
import { RuleEngine } from '../logic/RuleEngine';
import { Repo } from '../data/Repo';
import { Seeds } from '../data/Seeds';

/** 通用小标签按钮，用于选择条件指标、运算符与设备 */
@Component
struct Chip {
  @Prop label: string = '';
  @Prop selected: boolean = false;
  onTap: () => void = () => {
  };

  build() {
    Text(this.label)
      .fontSize(13)
      .fontWeight(this.selected ? FontWeight.Medium : FontWeight.Normal)
      .fontColor(this.selected ? Color.White : '#3B4A63')
      .backgroundColor(this.selected ? '#2E5BFF' : '#EEF2FF')
      .borderRadius(14)
      .padding({ left: 10, right: 10, top: 5, bottom: 5 })
      .margin({ right: 6, bottom: 6 })
      .onClick(() => {
        this.onTap();
      })
  }
}

interface RuleCardArg {
  item: AutoRule;
  index: number;
}

interface SliderSpec {
  label: string;
  unit: string;
  min: number;
  max: number;
  value: number;
  kind: number;
}

@Entry
@Component
struct Index {
  @State env: EnvData = Seeds.env();
  @State devices: DeviceState[] = Seeds.devices();
  @State rules: AutoRule[] = Seeds.rules();
  @State scenarios: Scenario[] = Seeds.scenarios();
  @State logs: ExecStep[] = [];
  @State conflicts: ConflictInfo[] = [];
  @State activeScenario: string = '';
  @State summary: string = '尚未执行演练';
  @State loaded: boolean = false;
  @State storageWarning: string = '';
  @State tabSel: number = 0;

  // 新增规则表单
  @State showEditor: boolean = false;
  @State newName: string = '';
  @State newPriority: string = '50';
  @State c1Key: string = 'temperature';
  @State c1Op: string = '>=';
  @State c1Value: string = '28';
  @State useCond2: boolean = false;
  @State c2Key: string = 'humidity';
  @State c2Op: string = '<';
  @State c2Value: string = '40';
  @State actDevice: string = 'ac';
  @State actType: string = 'level';
  @State actLevel: string = '60';
  @State editorTip: string = '';

  private repo: Repo = Repo.getInstance();

  aboutToAppear(): void {
    this.loadAll();
  }

  async loadAll(): Promise<void> {
    const ctx: common.UIAbilityContext = getContext(this) as common.UIAbilityContext;
    await this.repo.init(ctx);
    const savedRules: AutoRule[] | null = await this.repo.loadRules();
    const savedDevices: DeviceState[] | null = await this.repo.loadDevices();
    const savedEnv: EnvData | null = await this.repo.loadEnv();
    const savedLogs: ExecStep[] = await this.repo.loadLogs();
    const savedScene: string = await this.repo.loadScenarioId();

    this.rules = savedRules !== null ? savedRules : Seeds.rules();
    this.devices = savedDevices !== null ? savedDevices : Seeds.devices();
    this.env = savedEnv !== null ? savedEnv : Seeds.env();
    this.logs = savedLogs;
    this.activeScenario = savedScene;
    this.loaded = true;
    if (savedLogs.length > 0) {
      const latest: ExecStep = savedLogs[0];
      const timeText: string = latest.runAt !== undefined ? latest.runAt : '上次';
      this.summary = `已恢复 ${timeText} 的演练记录，共 ${savedLogs.length} 步，最近一条来自「${latest.ruleName}」`;
    }
    if (this.repo.isDegraded()) {
      this.storageWarning = this.repo.getLastError();
    }
    if (savedRules === null) {
      await this.repo.saveRules(this.rules);
    }
    if (savedDevices === null) {
      await this.repo.saveDevices(this.devices);
    }
    if (savedEnv === null) {
      await this.repo.saveEnv(this.env);
    }
  }

  nowText(): string {
    const d: Date = new Date();
    const h: string = d.getHours() < 10 ? `0${d.getHours()}` : `${d.getHours()}`;
    const m: string = d.getMinutes() < 10 ? `0${d.getMinutes()}` : `${d.getMinutes()}`;
    const s: string = d.getSeconds() < 10 ? `0${d.getSeconds()}` : `${d.getSeconds()}`;
    return `${h}:${m}:${s}`;
  }

  runningCount(): number {
    let count: number = 0;
    for (const d of this.devices) {
      if (d.on) {
        count = count + 1;
      }
    }
    return count;
  }

  async persistEnv(): Promise<void> {
    await this.repo.saveEnv(this.env);
  }

  async persistDevices(): Promise<void> {
    await this.repo.saveDevices(this.devices);
  }

  async persistRules(): Promise<void> {
    await this.repo.saveRules(this.rules);
  }

  async persistLogs(): Promise<void> {
    await this.repo.saveLogs(this.logs);
  }

  /** 执行一次联动演练，把结果写回设备、日志与冲突提示 */
  async runRehearsal(source: string): Promise<void> {
    const result: EvalResult = RuleEngine.evaluate(this.env, this.devices, this.rules);
    this.devices = result.devices;
    this.conflicts = result.conflicts;

    const runAt: string = this.nowText();
    const stamped: ExecStep[] = [];
    for (const step of result.steps) {
      stamped.push({
        seq: step.seq,
        ruleId: step.ruleId,
        ruleName: step.ruleName,
        priority: step.priority,
        conditionText: step.conditionText,
        actionText: step.actionText,
        changes: step.changes,
        suppressed: step.suppressed,
        note: step.note,
        runAt: runAt
      } as ExecStep);
    }
    this.logs = stamped.concat(this.logs);
    if (this.logs.length > 30) {
      this.logs = this.logs.slice(0, 30);
    }

    if (result.errors.length > 0) {
      this.summary = `${source}：${result.errors[0]}`;
    } else if (result.matched === 0) {
      this.summary = `${source}：没有规则被满足，设备保持原状`;
    } else {
      this.summary = `${source}：触发 ${result.matched} 条规则，执行 ${result.steps.length} 步，冲突 ${result.conflicts.length} 处`;
    }

    await this.persistDevices();
    await this.persistEnv();
    await this.persistLogs();
    promptAction.showToast({ message: this.summary, duration: 2000 });
  }

  applyScenario(item: Scenario): void {
    this.env = {
      temperature: item.env.temperature,
      humidity: item.env.humidity,
      lux: item.env.lux
    } as EnvData;
    this.activeScenario = item.id;
    this.repo.saveScenarioId(item.id);
    this.runRehearsal(`场景「${item.name}」`);
  }

  toggleDevice(index: number): void {
    const list: DeviceState[] = [];
    for (let i = 0; i < this.devices.length; i++) {
      const d: DeviceState = this.devices[i];
      list.push({
        id: d.id,
        name: d.name,
        icon: d.icon,
        on: i === index ? !d.on : d.on,
        level: d.level
      } as DeviceState);
    }
    this.devices = list;
    this.persistDevices();
    promptAction.showToast({
      message: `${this.devices[index].name}已${this.devices[index].on ? '开启' : '关闭'}`,
      duration: 1500
    });
  }

  setDeviceLevel(index: number, level: number): void {
    const list: DeviceState[] = [];
    for (let i = 0; i < this.devices.length; i++) {
      const d: DeviceState = this.devices[i];
      list.push({
        id: d.id,
        name: d.name,
        icon: d.icon,
        on: i === index ? true : d.on,
        level: i === index ? Math.round(level) : d.level
      } as DeviceState);
    }
    this.devices = list;
  }

  toggleRule(index: number): void {
    const list: AutoRule[] = [];
    for (let i = 0; i < this.rules.length; i++) {
      const r: AutoRule = this.rules[i];
      list.push({
        id: r.id,
        name: r.name,
        enabled: i === index ? !r.enabled : r.enabled,
        priority: r.priority,
        conditions: r.conditions,
        actions: r.actions
      } as AutoRule);
    }
    this.rules = list;
    this.persistRules();
  }

  adjustPriority(index: number, delta: number): void {
    const list: AutoRule[] = [];
    for (let i = 0; i < this.rules.length; i++) {
      const r: AutoRule = this.rules[i];
      let p: number = r.priority;
      if (i === index) {
        p = r.priority + delta;
        if (p > 100) {
          p = 100;
        }
        if (p < 0) {
          p = 0;
        }
      }
      list.push({
        id: r.id,
        name: r.name,
        enabled: r.enabled,
        priority: p,
        conditions: r.conditions,
        actions: r.actions
      } as AutoRule);
    }
    this.rules = list;
    this.persistRules();
  }

  deleteRule(index: number): void {
    AlertDialog.show({
      title: '删除规则',
      message: `确定删除「${this.rules[index].name}」？删除后不可恢复。`,
      primaryButton: {
        value: '取消',
        action: () => {
        }
      },
      secondaryButton: {
        value: '删除',
        fontColor: '#D93025',
        action: () => {
          const list: AutoRule[] = [];
          for (let i = 0; i < this.rules.length; i++) {
            if (i !== index) {
              list.push(this.rules[i]);
            }
          }
          this.rules = list;
          this.persistRules();
          promptAction.showToast({ message: '规则已删除', duration: 1500 });
        }
      }
    });
  }

  buildCondition(key: string, op: string, valueText: string): RuleCondition | null {
    const v: number = Number(valueText);
    if (valueText.trim().length === 0 || !Number.isFinite(v)) {
      return null;
    }
    return { key: key, op: op, value: v } as RuleCondition;
  }

  addRule(): void {
    this.editorTip = '';
    if (this.newName.trim().length === 0) {
      this.editorTip = '请填写规则名称';
      return;
    }
    const c1: RuleCondition | null = this.buildCondition(this.c1Key, this.c1Op, this.c1Value);
    if (c1 === null) {
      this.editorTip = '第一个条件的阈值需为数字';
      return;
    }
    const conditions: RuleCondition[] = [c1];
    if (this.useCond2) {
      const c2: RuleCondition | null = this.buildCondition(this.c2Key, this.c2Op, this.c2Value);
      if (c2 === null) {
        this.editorTip = '第二个条件的阈值需为数字';
        return;
      }
      conditions.push(c2);
    }
    const level: number = this.actType === 'level' ? Number(this.actLevel) : 0;
    const action: RuleAction = {
      deviceId: this.actDevice,
      action: this.actType,
      level: this.actType === 'level' ? RuleEngine.clampLevel(level) : 0
    } as RuleAction;

    let nextNo: number = 1;
    for (const r of this.rules) {
      const n: number = Number(r.id.replace('R', ''));
      if (Number.isFinite(n) && n >= nextNo) {
        nextNo = n + 1;
      }
    }
    const id: string = `R${nextNo < 10 ? '0' : ''}${nextNo}`;

    const candidate: AutoRule = {
      id: id,
      name: this.newName.trim(),
      enabled: true,
      priority: Number(this.newPriority),
      conditions: conditions,
      actions: [action]
    } as AutoRule;

    const errors: string[] = RuleEngine.validateRule(candidate);
    if (errors.length > 0) {
      this.editorTip = errors[0];
      return;
    }

    this.rules = this.rules.concat([candidate]);
    this.persistRules();
    this.newName = '';
    this.showEditor = false;
    promptAction.showToast({ message: `已新增规则 ${id}`, duration: 1500 });
  }

  @Builder
  buildHeader() {
    Column({ space: 4 }) {
      Row() {
        Text('联动实验室').fontSize(24).fontWeight(FontWeight.Bold).fontColor('#FFFFFF')
        Blank()
        Text('DormLinkLab').fontSize(12).fontColor('#C7D2FE')
      }
      .width('100%')

      Text('智能宿舍自动化规则编排 · Mock 环境演练')
        .fontSize(12)
        .fontColor('#C7D2FE')
        .width('100%')
    }
    .width('100%')
    .padding({ left: 18, right: 18, top: 16, bottom: 16 })
    .backgroundColor('#1B2559')
  }

  @Builder
  buildEnvCard() {
    Column({ space: 10 }) {
      Row() {
        Text('模拟环境数据').fontSize(15).fontWeight(FontWeight.Bold).fontColor('#1B2559')
        Blank()
        Text(`温度 ${this.env.temperature}℃`).fontSize(12).fontColor('#6B7A99')
      }.width('100%')

      this.envRow({ label: '温度', unit: '℃', min: 10, max: 40, value: this.env.temperature, kind: 0 } as SliderSpec)
      this.envRow({ label: '湿度', unit: '%', min: 20, max: 90, value: this.env.humidity, kind: 1 } as SliderSpec)
      this.envRow({ label: '光照', unit: 'lx', min: 0, max: 1000, value: this.env.lux, kind: 2 } as SliderSpec)
    }
    .width('100%')
    .padding(14)
    .backgroundColor(Color.White)
    .borderRadius(16)
  }

  @Builder
  envRow(spec: SliderSpec) {
    Column({ space: 2 }) {
      Row() {
        Text(spec.label).fontSize(13).fontColor('#3B4A63')
        Blank()
        Text(`${spec.value}${spec.unit}`).fontSize(13).fontWeight(FontWeight.Medium).fontColor('#2E5BFF')
      }.width('100%')

      Slider({ value: spec.value, min: spec.min, max: spec.max, step: 1 })
        .blockColor('#D6E0FF')
        .trackColor('#EEF2FF')
        .selectedColor('#2E5BFF')
        .onChange((v: number, mode: SliderChangeMode) => {
          if (spec.kind === 0) {
            this.env = { temperature: Math.round(v), humidity: this.env.humidity, lux: this.env.lux } as EnvData;
          } else if (spec.kind === 1) {
            this.env = { temperature: this.env.temperature, humidity: Math.round(v), lux: this.env.lux } as EnvData;
          } else {
            this.env = {
              temperature: this.env.temperature,
              humidity: this.env.humidity,
              lux: Math.round(v)
            } as EnvData;
          }
          if (mode === SliderChangeMode.End) {
            this.activeScenario = '';
            this.persistEnv();
          }
        })
    }
    .width('100%')
  }

  @Builder
  buildScenarioRow() {
    Column({ space: 8 }) {
      Row() {
        Text('环境场景演练').fontSize(15).fontWeight(FontWeight.Bold).fontColor('#1B2559')
        Blank()
        Text('切换即按新环境执行').fontSize(11).fontColor('#6B7A99')
      }.width('100%')

      Scroll() {
        Row() {
          ForEach(this.scenarios, (item: Scenario) => {
            Column({ space: 2 }) {
              Text(item.name).fontSize(13).fontWeight(FontWeight.Medium)
                .fontColor(this.activeScenario === item.id ? '#FFFFFF' : '#2E5BFF')
              Text(item.id).fontSize(10)
                .fontColor(this.activeScenario === item.id ? '#C7D2FE' : '#8A98B8')
            }
            .padding({ left: 14, right: 14, top: 8, bottom: 8 })
            .backgroundColor(this.activeScenario === item.id ? '#2E5BFF' : '#F1F4FF')
            .borderRadius(12)
            .margin({ right: 8 })
            .onClick(() => {
              this.applyScenario(item);
            })
          }, (item: Scenario) => item.id)
        }
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .width('100%')
    }
    .width('100%')
    .padding(14)
    .backgroundColor(Color.White)
    .borderRadius(16)
  }

  @Builder
  buildDeviceCard() {
    Column({ space: 10 }) {
      Row() {
        Text('设备状态').fontSize(15).fontWeight(FontWeight.Bold).fontColor('#1B2559')
        Blank()
        Text(`${this.runningCount()}/${this.devices.length} 台运行中`).fontSize(11).fontColor('#6B7A99')
      }.width('100%')

      ForEach(this.devices, (item: DeviceState, index: number) => {
        Column({ space: 4 }) {
          Row({ space: 8 }) {
            Text(item.icon).fontSize(20)
            Column({ space: 1 }) {
              Text(item.name).fontSize(14).fontColor('#1B2559')
              Text(`${item.on ? '运行中' : '已关闭'} · 档位 ${item.level}%`)
                .fontSize(11).fontColor('#8A98B8')
            }.alignItems(HorizontalAlign.Start)
            Blank()
            Toggle({ type: ToggleType.Switch, isOn: item.on })
              .selectedColor('#2E5BFF')
              .onChange(() => {
                this.toggleDevice(index);
              })
          }.width('100%')

          Slider({ value: item.level, min: 0, max: 100, step: 5 })
            .blockColor('#D6E0FF')
            .trackColor('#EEF2FF')
            .selectedColor('#6EE7B7')
            .onChange((v: number, mode: SliderChangeMode) => {
              this.setDeviceLevel(index, v);
              if (mode === SliderChangeMode.End) {
                this.persistDevices();
              }
            })
        }
        .width('100%')
        .padding({ top: 6, bottom: 6 })
      }, (item: DeviceState) => item.id)
    }
    .width('100%')
    .padding(14)
    .backgroundColor(Color.White)
    .borderRadius(16)
  }

  @Builder
  buildRunBar() {
    Column({ space: 8 }) {
      Row({ space: 10 }) {
        Button('按当前环境执行联动')
          .fontSize(15)
          .height(44)
          .layoutWeight(1)
          .backgroundColor('#2E5BFF')
          .onClick(() => {
            this.runRehearsal('手动演练');
          })
        Button('清空记录')
          .fontSize(13)
          .height(44)
          .backgroundColor('#EEF2FF')
          .fontColor('#3B4A63')
          .onClick(() => {
            this.logs = [];
            this.conflicts = [];
            this.summary = '日志已清空';
            this.persistLogs();
          })
      }.width('100%')

      Text(this.summary)
        .fontSize(12)
        .fontColor(this.conflicts.length > 0 ? '#B45309' : '#4B5563')
        .width('100%')
    }
    .width('100%')
    .padding(14)
    .backgroundColor(Color.White)
    .borderRadius(16)
  }

  @Builder
  buildConflictCard() {
    Column({ space: 6 }) {
      if (this.conflicts.length > 0) {
        Text(`冲突 ${this.conflicts.length} 处（高优先级已生效）`).fontSize(13)
          .fontWeight(FontWeight.Bold).fontColor('#92400E')
        ForEach(this.conflicts, (item: ConflictInfo) => {
          Text(`${item.deviceName}：${item.winnerRuleName} 胜出，${item.loserRuleName} 被压制`)
            .fontSize(12).fontColor('#92400E')
        }, (item: ConflictInfo) => `${item.winnerRuleId}_${item.loserRuleId}_${item.deviceId}`)
      }
    }
    .width('100%')
    .padding(this.conflicts.length > 0 ? 14 : 0)
    .backgroundColor(this.conflicts.length > 0 ? '#FFF7ED' : Color.Transparent)
    .borderRadius(16)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  buildOverview() {
    Scroll() {
      Column({ space: 12 }) {
        if (this.storageWarning.length > 0) {
          Text(this.storageWarning).fontSize(11).fontColor('#B42318').width('100%')
        }
        this.buildEnvCard()
        this.buildScenarioRow()
        this.buildDeviceCard()
        this.buildRunBar()
        this.buildConflictCard()
        this.buildLatestLog()
        Blank().height(20)
      }
      .width('100%')
      .padding({ left: 14, right: 14, top: 12 })
    }
    .scrollBar(BarState.Off)
    .layoutWeight(1)
  }

  @Builder
  buildLatestLog() {
    Column({ space: 8 }) {
      Row() {
        Text('最近一次执行').fontSize(15).fontWeight(FontWeight.Bold).fontColor('#1B2559')
        Blank()
        Text(`共 ${this.logs.length} 条记录`).fontSize(11).fontColor('#6B7A99')
      }.width('100%')

      if (this.logs.length === 0) {
        Text('还没有执行记录，点击上方按钮开始第一次联动演练').fontSize(12).fontColor('#8A98B8')
      } else {
        ForEach(this.logs.slice(0, 2), (step: ExecStep) => {
          this.logRow(step)
        }, (step: ExecStep) => `${step.runAt}_${step.ruleId}_${step.seq}`)
      }
    }
    .width('100%')
    .padding(14)
    .backgroundColor(Color.White)
    .borderRadius(16)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  logRow(step: ExecStep) {
    Column({ space: 3 }) {
      Row({ space: 6 }) {
        Text(`#${step.seq}`).fontSize(11).fontColor('#2E5BFF')
        Text(step.ruleName).fontSize(13).fontWeight(FontWeight.Medium).fontColor('#1B2559')
        Blank()
        Text(step.suppressed ? '被压制' : `P${step.priority}`)
          .fontSize(10)
          .fontColor(step.suppressed ? '#B45309' : '#6B7A99')
          .backgroundColor(step.suppressed ? '#FEF3C7' : '#F1F5F9')
          .borderRadius(8)
          .padding({ left: 6, right: 6, top: 2, bottom: 2 })
      }.width('100%')

      Text(`条件：${step.conditionText}`).fontSize(11).fontColor('#6B7A99')
      ForEach(step.changes, (change: DeviceChange) => {
        Text(`${change.deviceName} ${change.before} → ${change.after}`)
          .fontSize(11).fontColor('#0F766E')
      }, (change: DeviceChange) => `${step.ruleId}_${step.seq}_${change.deviceId}`)
      if (step.note.length > 0) {
        Text(step.note).fontSize(11).fontColor('#B45309')
      }
    }
    .width('100%')
    .padding({ top: 6, bottom: 6 })
  }

  @Builder
  buildRuleTab() {
    Scroll() {
      Column({ space: 12 }) {
        Row() {
          Column({ space: 2 }) {
            Text('自动化规则').fontSize(16).fontWeight(FontWeight.Bold).fontColor('#1B2559')
            Text('优先级大者先执行，同优先级按编号排序').fontSize(11).fontColor('#6B7A99')
          }.alignItems(HorizontalAlign.Start)
          Blank()
          Button(this.showEditor ? '收起' : '新增规则')
            .fontSize(12).height(34)
            .backgroundColor('#2E5BFF')
            .onClick(() => {
              this.showEditor = !this.showEditor;
            })
        }.width('100%')

        if (this.showEditor) {
          this.buildEditor()
        }

        ForEach(this.rules, (item: AutoRule, index: number) => {
          this.buildRuleCard({ item: item, index: index } as RuleCardArg)
        }, (item: AutoRule) => item.id)
        Blank().height(20)
      }
      .width('100%')
      .padding({ left: 14, right: 14, top: 12 })
      .alignItems(HorizontalAlign.Start)
    }
    .scrollBar(BarState.Off)
    .layoutWeight(1)
  }

  @Builder
  buildRuleCard(arg: RuleCardArg) {
    Column({ space: 6 }) {
      Row({ space: 8 }) {
        Text(arg.item.id).fontSize(11).fontColor('#2E5BFF')
          .backgroundColor('#EEF2FF').borderRadius(6).padding({ left: 6, right: 6, top: 2, bottom: 2 })
        Text(arg.item.name).fontSize(14).fontWeight(FontWeight.Medium).fontColor('#1B2559')
        Blank()
        Toggle({ type: ToggleType.Switch, isOn: arg.item.enabled })
          .selectedColor('#2E5BFF')
          .onChange(() => {
            this.toggleRule(arg.index);
          })
      }.width('100%')

      Text(`条件：${RuleEngine.describeConditions(arg.item.conditions)}`).fontSize(12).fontColor('#4B5563')
      Text(`动作：${RuleEngine.describeActions(arg.item.actions)}`).fontSize(12).fontColor('#4B5563')

      Row({ space: 8 }) {
        Text(`优先级 ${arg.item.priority}`).fontSize(11).fontColor('#6B7A99')
        Blank()
        Button('−10').fontSize(11).height(28).backgroundColor('#EEF2FF').fontColor('#3B4A63')
          .onClick(() => {
            this.adjustPriority(arg.index, -10);
          })
        Button('+10').fontSize(11).height(28).backgroundColor('#EEF2FF').fontColor('#3B4A63')
          .onClick(() => {
            this.adjustPriority(arg.index, 10);
          })
        Button('删除').fontSize(11).height(28).backgroundColor('#FEE2E2').fontColor('#B42318')
          .onClick(() => {
            this.deleteRule(arg.index);
          })
      }.width('100%')
    }
    .width('100%')
    .padding(14)
    .backgroundColor(Color.White)
    .borderRadius(16)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  buildEditor() {
    Column({ space: 10 }) {
      Text('新增规则').fontSize(14).fontWeight(FontWeight.Bold).fontColor('#1B2559')

      TextInput({ text: this.newName, placeholder: '规则名称，如 低温预热' })
        .height(38).fontSize(13)
        .onChange((v: string) => {
          this.newName = v;
        })

      Row({ space: 10 }) {
        Text('优先级').fontSize(12).fontColor('#4B5563')
        TextInput({ text: this.newPriority, placeholder: '0-100' })
          .type(InputType.Number)
          .height(34).fontSize(13).layoutWeight(1)
          .onChange((v: string) => {
            this.newPriority = v;
          })
      }.width('100%')

      Text('条件一（与后续条件为“且”关系）').fontSize(12).fontColor('#4B5563')
      Row() {
        ForEach(['temperature', 'humidity', 'lux'], (key: string) => {
          Chip({
            label: RuleEngine.envLabel(key),
            selected: this.c1Key === key,
            onTap: () => {
              this.c1Key = key;
            }
          })
        }, (key: string) => `c1_${key}`)
      }.width('100%')

      Row() {
        ForEach(['>', '>=', '<', '<=', '=='], (op: string) => {
          Chip({
            label: op,
            selected: this.c1Op === op,
            onTap: () => {
              this.c1Op = op;
            }
          })
        }, (op: string) => `c1op_${op}`)
        TextInput({ text: this.c1Value, placeholder: '阈值' })
          .type(InputType.Number).height(32).width(70).fontSize(12)
          .onChange((v: string) => {
            this.c1Value = v;
          })
      }.width('100%')

      Row({ space: 8 }) {
        Toggle({ type: ToggleType.Switch, isOn: this.useCond2 })
          .selectedColor('#2E5BFF')
          .onChange((isOn: boolean) => {
            this.useCond2 = isOn;
          })
        Text('增加第二个条件（双条件规则）').fontSize(12).fontColor('#4B5563')
      }.width('100%')

      if (this.useCond2) {
        Row() {
          ForEach(['temperature', 'humidity', 'lux'], (key: string) => {
            Chip({
              label: RuleEngine.envLabel(key),
              selected: this.c2Key === key,
              onTap: () => {
                this.c2Key = key;
              }
            })
          }, (key: string) => `c2_${key}`)
        }.width('100%')

        Row() {
          ForEach(['>', '>=', '<', '<=', '=='], (op: string) => {
            Chip({
              label: op,
              selected: this.c2Op === op,
              onTap: () => {
                this.c2Op = op;
              }
            })
          }, (op: string) => `c2op_${op}`)
          TextInput({ text: this.c2Value, placeholder: '阈值' })
            .type(InputType.Number).height(32).width(70).fontSize(12)
            .onChange((v: string) => {
              this.c2Value = v;
            })
        }.width('100%')
      }

      Text('执行动作').fontSize(12).fontColor('#4B5563')
      Row() {
        ForEach(['light', 'fan', 'ac', 'curtain'], (id: string) => {
          Chip({
            label: RuleEngine.deviceLabel(id),
            selected: this.actDevice === id,
            onTap: () => {
              this.actDevice = id;
            }
          })
        }, (id: string) => `act_${id}`)
      }.width('100%')

      Row({ space: 6 }) {
        ForEach(['on', 'off', 'level'], (type: string) => {
          Chip({
            label: type === 'on' ? '开启' : (type === 'off' ? '关闭' : '调档位'),
            selected: this.actType === type,
            onTap: () => {
              this.actType = type;
            }
          })
        }, (type: string) => `actt_${type}`)
        if (this.actType === 'level') {
          TextInput({ text: this.actLevel, placeholder: '0-100' })
            .type(InputType.Number).height(32).width(64).fontSize(12)
            .onChange((v: string) => {
              this.actLevel = v;
            })
        }
      }.width('100%')

      if (this.editorTip.length > 0) {
        Text(this.editorTip).fontSize(11).fontColor('#B42318')
      }

      Button('保存规则').fontSize(13).height(38).width('100%')
        .backgroundColor('#0F766E')
        .onClick(() => {
          this.addRule();
        })
    }
    .width('100%')
    .padding(14)
    .backgroundColor('#F8FAFF')
    .borderRadius(16)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  buildLogTab() {
    Column({ space: 10 }) {
      Row() {
        Text('执行记录').fontSize(16).fontWeight(FontWeight.Bold).fontColor('#1B2559')
        Blank()
        Text('保留最近 30 条').fontSize(11).fontColor('#6B7A99')
      }.width('100%').padding({ left: 14, right: 14, top: 12 })

      Column() {
        this.buildConflictCard()
      }.padding({ left: 14, right: 14 })

      Scroll() {
        Column({ space: 10 }) {
          if (this.logs.length === 0) {
            Text('暂无执行记录').fontSize(12).fontColor('#8A98B8').padding(20)
          }
          ForEach(this.logs, (step: ExecStep) => {
            Column({ space: 4 }) {
              Row({ space: 6 }) {
                Text(`#${step.seq}`).fontSize(11).fontColor('#2E5BFF')
                Text(step.ruleName).fontSize(13).fontWeight(FontWeight.Medium).fontColor('#1B2559')
                Blank()
                Text(step.runAt !== undefined ? step.runAt : '')
                  .fontSize(10).fontColor('#8A98B8')
                Text(step.suppressed ? '被压制' : `P${step.priority}`)
                  .fontSize(10)
                  .fontColor(step.suppressed ? '#B45309' : '#0F766E')
                  .backgroundColor(step.suppressed ? '#FEF3C7' : '#ECFDF5')
                  .borderRadius(8)
                  .padding({ left: 6, right: 6, top: 2, bottom: 2 })
              }.width('100%')

              Text(`触发条件：${step.conditionText}`).fontSize(11).fontColor('#6B7A99')
              Text(`下发动作：${step.actionText}`).fontSize(11).fontColor('#6B7A99')
              ForEach(step.changes, (change: DeviceChange) => {
                Text(`${change.deviceName} ${change.before} → ${change.after}`)
                  .fontSize(11).fontColor('#0F766E')
              }, (change: DeviceChange) => `${step.runAt}_${step.ruleId}_${step.seq}_${change.deviceId}`)
              if (step.note.length > 0) {
                Text(step.note).fontSize(11).fontColor('#B45309')
              }
            }
            .width('100%')
            .padding(12)
            .backgroundColor(Color.White)
            .borderRadius(14)
            .alignItems(HorizontalAlign.Start)
          }, (step: ExecStep) => `${step.runAt}_${step.ruleId}_${step.seq}`)
          Blank().height(20)
        }
        .width('100%')
        .padding({ left: 14, right: 14 })
      }
      .scrollBar(BarState.Off)
      .layoutWeight(1)
    }
    .width('100%')
    .layoutWeight(1)
  }

  build() {
    Column() {
      this.buildHeader()
      if (!this.loaded) {
        Column() {
          LoadingProgress().width(48).height(48).color('#2E5BFF')
          Text('正在恢复本地存档…').fontSize(12).fontColor('#6B7A99').margin({ top: 8 })
        }
        .layoutWeight(1).justifyContent(FlexAlign.Center).width('100%')
      } else {
        Tabs({ barPosition: BarPosition.Start, index: this.tabSel }) {
          TabContent() {
            this.buildOverview()
          }.tabBar('总览')

          TabContent() {
            this.buildRuleTab()
          }.tabBar('规则')

          TabContent() {
            this.buildLogTab()
          }.tabBar('记录')
        }
        .barHeight(52)
        .barMode(BarMode.Fixed)
        .backgroundColor('#F4F6FB')
        .onChange((index: number) => {
          this.tabSel = index;
        })
        .layoutWeight(1)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#F4F6FB')
  }
}





