import { AutoRule, DeviceState, EnvData, RuleAction, RuleCondition, Scenario } from '../model/Types';

/** 预置数据：首次启动时写入，之后以本地持久化数据为准 */
export class Seeds {
  static devices(): DeviceState[] {
    return [
      { id: 'light', name: '主照明灯', icon: '💡', on: true, level: 60 } as DeviceState,
      { id: 'fan', name: '排风扇', icon: '🌀', on: false, level: 0 } as DeviceState,
      { id: 'ac', name: '空调', icon: '❄️', on: false, level: 0 } as DeviceState,
      { id: 'curtain', name: '电动窗帘', icon: '🪟', on: true, level: 80 } as DeviceState
    ];
  }

  static env(): EnvData {
    return { temperature: 26, humidity: 55, lux: 420 } as EnvData;
  }

  /** 5 条预置规则，其中 R02、R04 为双条件规则，R01 与 R05 在高温时构成冲突 */
  static rules(): AutoRule[] {
    return [
      {
        id: 'R01',
        name: '高温制冷',
        enabled: true,
        priority: 80,
        conditions: [{ key: 'temperature', op: '>=', value: 28 } as RuleCondition],
        actions: [{ deviceId: 'ac', action: 'level', level: 62 } as RuleAction]
      } as AutoRule,
      {
        id: 'R02',
        name: '高温干燥双条件排风',
        enabled: true,
        priority: 60,
        conditions: [
          { key: 'temperature', op: '>=', value: 30 } as RuleCondition,
          { key: 'humidity', op: '<', value: 40 } as RuleCondition
        ],
        actions: [
          { deviceId: 'fan', action: 'on', level: 0 } as RuleAction,
          { deviceId: 'ac', action: 'level', level: 45 } as RuleAction
        ]
      } as AutoRule,
      {
        id: 'R03',
        name: '光线不足补光',
        enabled: true,
        priority: 50,
        conditions: [{ key: 'lux', op: '<', value: 200 } as RuleCondition],
        actions: [{ deviceId: 'light', action: 'level', level: 72 } as RuleAction]
      } as AutoRule,
      {
        id: 'R04',
        name: '深夜静音熄灯',
        enabled: true,
        priority: 95,
        conditions: [
          { key: 'lux', op: '<', value: 50 } as RuleCondition,
          { key: 'temperature', op: '<', value: 26 } as RuleCondition
        ],
        actions: [
          { deviceId: 'light', action: 'off', level: 0 } as RuleAction,
          { deviceId: 'fan', action: 'off', level: 0 } as RuleAction
        ]
      } as AutoRule,
      {
        id: 'R05',
        name: '节能限温',
        enabled: true,
        priority: 30,
        conditions: [{ key: 'temperature', op: '>=', value: 28 } as RuleCondition],
        actions: [{ deviceId: 'ac', action: 'off', level: 0 } as RuleAction]
      } as AutoRule
    ];
  }

  /** 两组以上环境场景，用于快速切换 Mock 数据演练 */
  static scenarios(): Scenario[] {
    return [
      {
        id: 'S1',
        name: '午间闷热',
        desc: '33℃ / 35%RH / 820lx：高温且干燥，双条件规则应被触发',
        env: { temperature: 33, humidity: 35, lux: 820 } as EnvData
      } as Scenario,
      {
        id: 'S2',
        name: '深夜归寝',
        desc: '24℃ / 55%RH / 30lx：低照度低温，进入静音熄灯分支',
        env: { temperature: 24, humidity: 55, lux: 30 } as EnvData
      } as Scenario,
      {
        id: 'S3',
        name: '阴雨自习',
        desc: '20℃ / 85%RH / 120lx：潮湿低照度，只触发补光规则',
        env: { temperature: 20, humidity: 85, lux: 120 } as EnvData
      } as Scenario
    ];
  }
}

