/**
 * 联动实验室 - 业务数据模型
 * 所有可持久化对象均以纯数据接口描述，便于 JSON 序列化与单元测试构造 Mock。
 */

/** 可调整的模拟环境数据键 */
export enum EnvKey {
  TEMPERATURE = 'temperature',
  HUMIDITY = 'humidity',
  LUX = 'lux'
}

/** 可控制设备标识 */
export enum DeviceId {
  LIGHT = 'light',
  FAN = 'fan',
  AC = 'ac',
  CURTAIN = 'curtain'
}

/** 设备动作类型 */
export enum ActionType {
  ON = 'on',
  OFF = 'off',
  LEVEL = 'level'
}

/** 条件比较运算符 */
export enum CompareOp {
  GT = '>',
  GTE = '>=',
  LT = '<',
  LTE = '<=',
  EQ = '=='
}

/** 环境快照：三项可调整的模拟数据 */
export interface EnvData {
  temperature: number;
  humidity: number;
  lux: number;
}

/** 单台设备状态 */
export interface DeviceState {
  id: string;
  name: string;
  icon: string;
  on: boolean;
  level: number;
}

/** 规则条件：环境键 + 运算符 + 阈值 */
export interface RuleCondition {
  key: string;
  op: string;
  value: number;
}

/** 规则动作：目标设备 + 动作 + 档位 */
export interface RuleAction {
  deviceId: string;
  action: string;
  level: number;
}

/** 一条自动联动规则 */
export interface AutoRule {
  id: string;
  name: string;
  enabled: boolean;
  priority: number;
  conditions: RuleCondition[];
  actions: RuleAction[];
}

/** 一次设备状态变化，用于执行日志留痕 */
export interface DeviceChange {
  deviceId: string;
  deviceName: string;
  before: string;
  after: string;
}

/** 一次规则执行记录（含被压制记录） */
export interface ExecStep {
  seq: number;
  ruleId: string;
  ruleName: string;
  priority: number;
  conditionText: string;
  actionText: string;
  changes: DeviceChange[];
  suppressed: boolean;
  note: string;
  runAt?: string;
}

/** 冲突信息：同设备被高低优先级规则同时控制 */
export interface ConflictInfo {
  deviceId: string;
  deviceName: string;
  winnerRuleId: string;
  winnerRuleName: string;
  loserRuleId: string;
  loserRuleName: string;
  detail: string;
}

/** 一次演练的完整结果 */
export interface EvalResult {
  devices: DeviceState[];
  steps: ExecStep[];
  conflicts: ConflictInfo[];
  errors: string[];
  triggeredRuleIds: string[];
  matched: number;
}

/** 预置模拟场景 */
export interface Scenario {
  id: string;
  name: string;
  desc: string;
  env: EnvData;
}
