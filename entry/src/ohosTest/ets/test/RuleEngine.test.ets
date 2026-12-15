import { describe, it, expect } from '@ohos/hypium';
import { AutoRule, DeviceState, EnvData, EvalResult } from '../../../main/ets/model/Types';
import { RuleEngine } from '../../../main/ets/logic/RuleEngine';
import { Seeds } from '../../../main/ets/data/Seeds';

/** Mock 环境：午间闷热，温度高、湿度低、光照强 */
function hotEnv(): EnvData {
  return { temperature: 33, humidity: 35, lux: 820 } as EnvData;
}

/** Mock 环境：深夜，低照度、低温 */
function nightEnv(): EnvData {
  return { temperature: 24, humidity: 55, lux: 30 } as EnvData;
}

function baseDevices(): DeviceState[] {
  return Seeds.devices();
}

export default function ruleEngineTest() {
  describe('RuleEngineTest', () => {
    it('normal_single_condition_triggers', 0, () => {
      const rules: AutoRule[] = [{
        id: 'T01',
        name: '高温制冷',
        enabled: true,
        priority: 80,
        conditions: [{ key: 'temperature', op: '>=', value: 28 }],
        actions: [{ deviceId: 'ac', action: 'level', level: 62 }]
      } as AutoRule];
      const result: EvalResult = RuleEngine.evaluate(hotEnv(), baseDevices(), rules);
      expect(result.matched).assertEqual(1);
      expect(result.steps.length).assertEqual(1);
      expect(result.devices[2].on).assertTrue();
      expect(result.devices[2].level).assertEqual(62);
      expect(result.conflicts.length).assertEqual(0);
    });

    it('normal_dual_condition_and_triggers', 0, () => {
      const rules: AutoRule[] = [{
        id: 'T02',
        name: '高温干燥排风',
        enabled: true,
        priority: 60,
        conditions: [
          { key: 'temperature', op: '>=', value: 30 },
          { key: 'humidity', op: '<', value: 40 }
        ],
        actions: [{ deviceId: 'fan', action: 'on', level: 0 }]
      } as AutoRule];
      const result: EvalResult = RuleEngine.evaluate(hotEnv(), baseDevices(), rules);
      expect(result.matched).assertEqual(1);
      expect(result.devices[1].on).assertTrue();
    });

    it('normal_dual_condition_partial_false_not_trigger', 0, () => {
      const rules: AutoRule[] = [{
        id: 'T03',
        name: '高温干燥排风',
        enabled: true,
        priority: 60,
        conditions: [
          { key: 'temperature', op: '>=', value: 30 },
          { key: 'humidity', op: '<', value: 40 }
        ],
        actions: [{ deviceId: 'fan', action: 'on', level: 0 }]
      } as AutoRule];
      const wetEnv: EnvData = { temperature: 33, humidity: 75, lux: 200 } as EnvData;
      const result: EvalResult = RuleEngine.evaluate(wetEnv, baseDevices(), rules);
      expect(result.matched).assertEqual(0);
      expect(result.steps.length).assertEqual(0);
      expect(result.devices[1].on).assertFalse();
    });

    it('boundary_threshold_equal_triggers', 0, () => {
      const rules: AutoRule[] = [{
        id: 'T04',
        name: '阈值取等',
        enabled: true,
        priority: 50,
        conditions: [{ key: 'temperature', op: '>=', value: 28 }],
        actions: [{ deviceId: 'ac', action: 'on', level: 50 }]
      } as AutoRule];
      const edgeEnv: EnvData = { temperature: 28, humidity: 50, lux: 300 } as EnvData;
      const result: EvalResult = RuleEngine.evaluate(edgeEnv, baseDevices(), rules);
      expect(result.matched).assertEqual(1);
      expect(result.devices[2].on).assertTrue();
    });

    it('boundary_level_clamped_to_max', 0, () => {
      const rules: AutoRule[] = [{
        id: 'T05',
        name: '档位越界',
        enabled: true,
        priority: 40,
        conditions: [{ key: 'lux', op: '<', value: 100 }],
        actions: [{ deviceId: 'light', action: 'level', level: 120 }]
      } as AutoRule];
      const result: EvalResult = RuleEngine.evaluate(nightEnv(), baseDevices(), rules);
      expect(result.devices[0].level).assertEqual(100);
      expect(RuleEngine.clampLevel(-20)).assertEqual(0);
    });

    it('boundary_empty_rules_no_change', 0, () => {
      const result: EvalResult = RuleEngine.evaluate(hotEnv(), baseDevices(), []);
      expect(result.matched).assertEqual(0);
      expect(result.steps.length).assertEqual(0);
      expect(result.errors.length).assertEqual(0);
      expect(result.devices[2].on).assertFalse();
    });

    it('exception_rule_without_action_skipped', 0, () => {
      const broken: AutoRule = {
        id: 'T06',
        name: '缺少动作',
        enabled: true,
        priority: 70,
        conditions: [{ key: 'temperature', op: '>=', value: 25 }],
        actions: []
      } as AutoRule;
      const result: EvalResult = RuleEngine.evaluate(hotEnv(), baseDevices(), [broken]);
      expect(result.matched).assertEqual(0);
      expect(result.errors.length).assertEqual(1);
      expect(result.devices[2].on).assertFalse();
    });

    it('exception_unknown_device_reported', 0, () => {
      const badDevice: AutoRule = {
        id: 'T07',
        name: '未知设备',
        enabled: true,
        priority: 70,
        conditions: [{ key: 'temperature', op: '>=', value: 25 }],
        actions: [{ deviceId: 'heater', action: 'on', level: 0 }]
      } as AutoRule;
      const result: EvalResult = RuleEngine.evaluate(hotEnv(), baseDevices(), [badDevice]);
      expect(result.matched).assertEqual(0);
      expect(result.errors.length >= 1).assertTrue();
      expect(result.steps.length).assertEqual(0);
      expect(result.devices.length).assertEqual(4);
    });

    it('exception_invalid_env_aborts', 0, () => {
      const badEnv: EnvData = { temperature: Number.NaN, humidity: 50, lux: 300 } as EnvData;
      const result: EvalResult = RuleEngine.evaluate(badEnv, baseDevices(), Seeds.rules());
      expect(result.steps.length).assertEqual(0);
      expect(result.errors.length).assertEqual(1);
    });

    it('conflict_higher_priority_wins', 0, () => {
      const rules: AutoRule[] = [
        {
          id: 'T08',
          name: '强力制冷',
          enabled: true,
          priority: 80,
          conditions: [{ key: 'temperature', op: '>=', value: 28 }],
          actions: [{ deviceId: 'ac', action: 'level', level: 62 }]
        } as AutoRule,
        {
          id: 'T09',
          name: '节能关机',
          enabled: true,
          priority: 30,
          conditions: [{ key: 'temperature', op: '>=', value: 28 }],
          actions: [{ deviceId: 'ac', action: 'off', level: 0 }]
        } as AutoRule
      ];
      const result: EvalResult = RuleEngine.evaluate(hotEnv(), baseDevices(), rules);
      expect(result.conflicts.length).assertEqual(1);
      expect(result.steps[0].ruleId).assertEqual('T08');
      expect(result.steps[1].suppressed).assertTrue();
      expect(result.devices[2].on).assertTrue();
      expect(result.devices[2].level).assertEqual(62);
    });

    it('persistence_rules_round_trip', 0, () => {
      const rules: AutoRule[] = Seeds.rules();
      const encoded: string = JSON.stringify(rules);
      const parsed: AutoRule[] = JSON.parse(encoded) as AutoRule[];
      expect(parsed.length).assertEqual(rules.length);
      expect(parsed[0].id).assertEqual(rules[0].id);
      expect(parsed[0].conditions.length).assertEqual(rules[0].conditions.length);
      expect(parsed[0].conditions[0].value).assertEqual(rules[0].conditions[0].value);
      expect(parsed[4].name).assertEqual(rules[4].name);
      const reloaded: EvalResult = RuleEngine.evaluate(hotEnv(), baseDevices(), parsed);
      expect(reloaded.matched).assertEqual(3);
      expect(reloaded.conflicts.length).assertEqual(2);
    });

    it('exception_disabled_rule_skipped', 0, () => {
      const rules: AutoRule[] = Seeds.rules();
      rules[0].enabled = false;
      const result: EvalResult = RuleEngine.evaluate(hotEnv(), baseDevices(), rules);
      expect(result.matched).assertEqual(2);
      expect(result.triggeredRuleIds.includes('R01')).assertFalse();
    });
  });
}

