import {
  ActionType,
  AutoRule,
  CompareOp,
  ConflictInfo,
  DeviceChange,
  DeviceState,
  EnvData,
  EvalResult,
  ExecStep,
  RuleAction,
  RuleCondition
} from '../model/Types';

/** 冲突判定使用的占位声明，记录某设备已被哪条规则以何种目标抢占 */
interface Claim {
  ruleId: string;
  ruleName: string;
  signature: string;
}

/**
 * 规则引擎：纯函数实现，不依赖 UI 与存储，便于用 Mock 数据做单元测试。
 * 执行顺序规则：priority 大者先执行；优先级相同按规则 id 升序，保证结果可复现。
 */
export class RuleEngine {
  static readonly MIN_LEVEL: number = 0;
  static readonly MAX_LEVEL: number = 100;

  /** 档位裁剪到 0~100，非数字按 0 处理 */
  static clampLevel(value: number): number {
    if (!Number.isFinite(value)) {
      return RuleEngine.MIN_LEVEL;
    }
    const v: number = Math.round(value);
    if (v < RuleEngine.MIN_LEVEL) {
      return RuleEngine.MIN_LEVEL;
    }
    if (v > RuleEngine.MAX_LEVEL) {
      return RuleEngine.MAX_LEVEL;
    }
    return v;
  }

  /** 取环境指标值，未知键返回 NaN（比较结果恒为 false，不会误触发） */
  static envValue(key: string, env: EnvData): number {
    if (key === 'temperature') {
      return env.temperature;
    }
    if (key === 'humidity') {
      return env.humidity;
    }
    if (key === 'lux') {
      return env.lux;
    }
    return Number.NaN;
  }

  /** 单条件判定，阈值处取等号按运算符语义（如 >= 在 28 时成立） */
  static judge(cond: RuleCondition, env: EnvData): boolean {
    const actual: number = RuleEngine.envValue(cond.key, env);
    if (!Number.isFinite(actual) || !Number.isFinite(cond.value)) {
      return false;
    }
    switch (cond.op) {
      case CompareOp.GT:
        return actual > cond.value;
      case CompareOp.GTE:
        return actual >= cond.value;
      case CompareOp.LT:
        return actual < cond.value;
      case CompareOp.LTE:
        return actual <= cond.value;
      case CompareOp.EQ:
        return actual === cond.value;
      default:
        return false;
    }
  }

  /** 全部条件同时成立才触发（多条件为“与”关系） */
  static judgeAll(conds: RuleCondition[], env: EnvData): boolean {
    if (conds.length === 0) {
      return false;
    }
    for (const cond of conds) {
      if (!RuleEngine.judge(cond, env)) {
        return false;
      }
    }
    return true;
  }

  static envLabel(key: string): string {
    if (key === 'temperature') {
      return '温度';
    }
    if (key === 'humidity') {
      return '湿度';
    }
    if (key === 'lux') {
      return '光照';
    }
    return '未知指标';
  }

  static envUnit(key: string): string {
    if (key === 'temperature') {
      return '℃';
    }
    if (key === 'humidity') {
      return '%';
    }
    if (key === 'lux') {
      return 'lx';
    }
    return '';
  }

  static deviceLabel(deviceId: string): string {
    if (deviceId === 'light') {
      return '主照明灯';
    }
    if (deviceId === 'fan') {
      return '排风扇';
    }
    if (deviceId === 'ac') {
      return '空调';
    }
    if (deviceId === 'curtain') {
      return '电动窗帘';
    }
    return deviceId;
  }

  static describeCondition(cond: RuleCondition): string {
    return `${RuleEngine.envLabel(cond.key)}${cond.op}${cond.value}${RuleEngine.envUnit(cond.key)}`;
  }

  static describeConditions(conds: RuleCondition[]): string {
    if (conds.length === 0) {
      return '未设置条件';
    }
    const parts: string[] = [];
    for (const cond of conds) {
      parts.push(RuleEngine.describeCondition(cond));
    }
    return parts.join(' 且 ');
  }

  static describeAction(action: RuleAction): string {
    const name: string = RuleEngine.deviceLabel(action.deviceId);
    if (action.action === ActionType.ON) {
      return `${name}开启`;
    }
    if (action.action === ActionType.OFF) {
      return `${name}关闭`;
    }
    if (action.action === ActionType.LEVEL) {
      return `${name}调至${RuleEngine.clampLevel(action.level)}%`;
    }
    return `${name}执行未知动作`;
  }

  static describeActions(actions: RuleAction[]): string {
    if (actions.length === 0) {
      return '未设置动作';
    }
    const parts: string[] = [];
    for (const action of actions) {
      parts.push(RuleEngine.describeAction(action));
    }
    return parts.join('、');
  }

  /** 设备状态的可读文本，用于日志 before/after 对比 */
  static describeDevice(device: DeviceState): string {
    return `${device.on ? '开' : '关'}·${device.level}%`;
  }

  /** 规则合法性校验，返回错误描述列表，空数组表示合法 */
  static validateRule(rule: AutoRule): string[] {
    const errors: string[] = [];
    if (rule.id.trim().length === 0) {
      errors.push('规则缺少编号');
    }
    if (rule.name.trim().length === 0) {
      errors.push(`规则 ${rule.id} 缺少名称`);
    }
    if (!Number.isFinite(rule.priority) || rule.priority < 0 || rule.priority > 100) {
      errors.push(`规则 ${rule.name} 优先级需在 0~100`);
    }
    if (rule.conditions.length === 0 || rule.conditions.length > 3) {
      errors.push(`规则 ${rule.name} 条件数量需为 1~3 个`);
    }
    for (const cond of rule.conditions) {
      const keyOk: boolean = cond.key === 'temperature' || cond.key === 'humidity' || cond.key === 'lux';
      if (!keyOk) {
        errors.push(`规则 ${rule.name} 含未知环境指标 ${cond.key}`);
      }
      if (!Number.isFinite(cond.value)) {
        errors.push(`规则 ${rule.name} 阈值非法`);
      }
      const opOk: boolean = cond.op === '>' || cond.op === '>=' || cond.op === '<' ||
        cond.op === '<=' || cond.op === '==';
      if (!opOk) {
        errors.push(`规则 ${rule.name} 含未知运算符 ${cond.op}`);
      }
    }
    if (rule.actions.length === 0) {
      errors.push(`规则 ${rule.name} 未设置执行动作`);
    }
    for (const action of rule.actions) {
      const devOk: boolean = action.deviceId === 'light' || action.deviceId === 'fan' ||
        action.deviceId === 'ac' || action.deviceId === 'curtain';
      if (!devOk) {
        errors.push(`规则 ${rule.name} 含未知设备 ${action.deviceId}`);
      }
      const actOk: boolean = action.action === 'on' || action.action === 'off' || action.action === 'level';
      if (!actOk) {
        errors.push(`规则 ${rule.name} 含未知动作 ${action.action}`);
      }
    }
    return errors;
  }

  static copyDevices(devices: DeviceState[]): DeviceState[] {
    const out: DeviceState[] = [];
    for (const d of devices) {
      out.push({
        id: d.id,
        name: d.name,
        icon: d.icon,
        on: d.on,
        level: d.level
      } as DeviceState);
    }
    return out;
  }

  /**
   * 执行一次联动演练：
   * 1) 校验环境数据；2) 按优先级收集全部条件成立的规则；
   * 3) 顺序下发动作，同设备被不同目标抢占时保留高优先级结果并记录冲突；
   * 4) 输出执行日志（含被压制记录）与最终设备状态。
   */
  static evaluate(env: EnvData, devices: DeviceState[], rules: AutoRule[]): EvalResult {
    const steps: ExecStep[] = [];
    const conflicts: ConflictInfo[] = [];
    const errors: string[] = [];
    const triggeredRuleIds: string[] = [];
    const work: DeviceState[] = RuleEngine.copyDevices(devices);

    const envOk: boolean = Number.isFinite(env.temperature) && Number.isFinite(env.humidity) &&
      Number.isFinite(env.lux);
    if (!envOk) {
      errors.push('环境数据非法，已终止本次演练');
      return {
        devices: work,
        steps: steps,
        conflicts: conflicts,
        errors: errors,
        triggeredRuleIds: triggeredRuleIds,
        matched: 0
      } as EvalResult;
    }

    const sorted: AutoRule[] = rules.slice();
    sorted.sort((a: AutoRule, b: AutoRule) => {
      if (b.priority !== a.priority) {
        return b.priority - a.priority;
      }
      return a.id < b.id ? -1 : 1;
    });

    const claims: Map<string, Claim> = new Map<string, Claim>();

    for (const rule of sorted) {
      if (!rule.enabled) {
        continue;
      }
      const invalid: string[] = RuleEngine.validateRule(rule);
      if (invalid.length > 0) {
        for (const item of invalid) {
          errors.push(item);
        }
        continue;
      }
      if (!RuleEngine.judgeAll(rule.conditions, env)) {
        continue;
      }
      triggeredRuleIds.push(rule.id);

      const changes: DeviceChange[] = [];
      const notes: string[] = [];
      let applied: number = 0;
      let suppressed: number = 0;

      for (const action of rule.actions) {
        let targetIndex: number = -1;
        for (let i = 0; i < work.length; i++) {
          if (work[i].id === action.deviceId) {
            targetIndex = i;
            break;
          }
        }
        if (targetIndex < 0) {
          errors.push(`规则 ${rule.name} 指向的设备不存在：${action.deviceId}`);
          continue;
        }
        const target: DeviceState = work[targetIndex];
        const before: string = RuleEngine.describeDevice(target);
        let signature: string = '';
        let nextOn: boolean = target.on;
        let nextLevel: number = target.level;

        if (action.action === ActionType.ON) {
          signature = 'on';
          nextOn = true;
          nextLevel = target.level > 0 ? target.level : 60;
        } else if (action.action === ActionType.OFF) {
          signature = 'off';
          nextOn = false;
        } else {
          nextLevel = RuleEngine.clampLevel(action.level);
          signature = `level:${nextLevel}`;
          nextOn = true;
        }

        const claim: Claim | undefined = claims.get(action.deviceId);
        if (claim !== undefined && claim.ruleId !== rule.id && claim.signature !== signature) {
          suppressed = suppressed + 1;
          notes.push(`与 ${claim.ruleName}(优先级更高) 冲突，本次动作被压制`);
          conflicts.push({
            deviceId: action.deviceId,
            deviceName: RuleEngine.deviceLabel(action.deviceId),
            winnerRuleId: claim.ruleId,
            winnerRuleName: claim.ruleName,
            loserRuleId: rule.id,
            loserRuleName: rule.name,
            detail: `${RuleEngine.deviceLabel(action.deviceId)}已被 ${claim.ruleName} 设定为 ${claim.signature}，` +
              `${rule.name} 的 ${RuleEngine.describeAction(action)} 未生效`
          } as ConflictInfo);
          continue;
        }

        target.on = nextOn;
        target.level = nextLevel;
        claims.set(action.deviceId, { ruleId: rule.id, ruleName: rule.name, signature: signature } as Claim);
        applied = applied + 1;
        changes.push({
          deviceId: action.deviceId,
          deviceName: RuleEngine.deviceLabel(action.deviceId),
          before: before,
          after: RuleEngine.describeDevice(target)
        } as DeviceChange);
      }

      steps.push({
        seq: steps.length + 1,
        ruleId: rule.id,
        ruleName: rule.name,
        priority: rule.priority,
        conditionText: RuleEngine.describeConditions(rule.conditions),
        actionText: RuleEngine.describeActions(rule.actions),
        changes: changes,
        suppressed: applied === 0 && suppressed > 0,
        note: notes.join('；')
      } as ExecStep);
    }

    return {
      devices: work,
      steps: steps,
      conflicts: conflicts,
      errors: errors,
      triggeredRuleIds: triggeredRuleIds,
      matched: triggeredRuleIds.length
    } as EvalResult;
  }
}
