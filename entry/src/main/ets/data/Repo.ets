import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { AutoRule, DeviceState, EnvData, ExecStep, RuleAction, RuleCondition } from '../model/Types';

/** 持久化键名，集中管理避免散落的字符串 */
export class StoreKey {
  static readonly RULES: string = 'rules_json';
  static readonly DEVICES: string = 'devices_json';
  static readonly ENV: string = 'env_json';
  static readonly LOGS: string = 'logs_json';
  static readonly FAVORITE_SCENARIO: string = 'scenario_id';
}

/**
 * 本地存储仓库：封装 Preferences 的读写与 JSON 解析容错。
 * 设计要点：
 * 1) 单例，Ability 启动时 init，页面只依赖单例；
 * 2) 任一次写入失败不抛异常打断业务，记录 lastError 供界面提示；
 * 3) 读取内容损坏时返回 null，由上层回落到预置数据。
 */
export class Repo {
  private static instance: Repo | null = null;
  private store: preferences.Preferences | null = null;
  private lastError: string = '';
  private degraded: boolean = false;

  static getInstance(): Repo {
    if (Repo.instance === null) {
      Repo.instance = new Repo();
    }
    return Repo.instance;
  }

  async init(context: common.UIAbilityContext): Promise<void> {
    try {
      this.store = await preferences.getPreferences(context, 'dorm_link_store');
      this.degraded = false;
    } catch (e) {
      this.degraded = true;
      this.lastError = `偏好数据库打开失败：${(e as BusinessError).message}`;
    }
  }

  getLastError(): string {
    return this.lastError;
  }

  isDegraded(): boolean {
    return this.degraded;
  }

  private async put(key: string, value: string): Promise<boolean> {
    if (this.store === null) {
      this.degraded = true;
      this.lastError = '存储未初始化，本次修改仅保存在内存中';
      return false;
    }
    try {
      await this.store.put(key, value);
      await this.store.flush();
      return true;
    } catch (e) {
      this.lastError = `写入失败：${(e as BusinessError).message}`;
      return false;
    }
  }

  private async read(key: string): Promise<string> {
    if (this.store === null) {
      return '';
    }
    try {
      const value: preferences.ValueType = await this.store.get(key, '');
      return typeof value === 'string' ? value as string : '';
    } catch (e) {
      this.lastError = `读取失败：${(e as BusinessError).message}`;
      return '';
    }
  }

  async saveRules(rules: AutoRule[]): Promise<boolean> {
    return this.put(StoreKey.RULES, JSON.stringify(rules));
  }

  /** 读取规则，内容缺失或损坏返回 null 由上层回落到预置规则 */
  async loadRules(): Promise<AutoRule[] | null> {
    const raw: string = await this.read(StoreKey.RULES);
    if (raw.length === 0) {
      return null;
    }
    try {
      return JSON.parse(raw) as AutoRule[];
    } catch (e) {
      this.lastError = '规则数据解析失败，已回落到预置规则';
      return null;
    }
  }

  async saveDevices(devices: DeviceState[]): Promise<boolean> {
    return this.put(StoreKey.DEVICES, JSON.stringify(devices));
  }

  async loadDevices(): Promise<DeviceState[] | null> {
    const raw: string = await this.read(StoreKey.DEVICES);
    if (raw.length === 0) {
      return null;
    }
    try {
      return JSON.parse(raw) as DeviceState[];
    } catch (e) {
      return null;
    }
  }

  async saveEnv(env: EnvData): Promise<boolean> {
    return this.put(StoreKey.ENV, JSON.stringify(env));
  }

  async loadEnv(): Promise<EnvData | null> {
    const raw: string = await this.read(StoreKey.ENV);
    if (raw.length === 0) {
      return null;
    }
    try {
      return JSON.parse(raw) as EnvData;
    } catch (e) {
      return null;
    }
  }

  /** 日志最多保留 30 条，避免 Preferences 体积无限增长 */
  async saveLogs(logs: ExecStep[]): Promise<boolean> {
    const limited: ExecStep[] = logs.length > 30 ? logs.slice(0, 30) : logs;
    return this.put(StoreKey.LOGS, JSON.stringify(limited));
  }

  async loadLogs(): Promise<ExecStep[]> {
    const raw: string = await this.read(StoreKey.LOGS);
    if (raw.length === 0) {
      return [];
    }
    try {
      const parsed: ExecStep[] = JSON.parse(raw) as ExecStep[];
      return parsed;
    } catch (e) {
      return [];
    }
  }

  async saveScenarioId(id: string): Promise<boolean> {
    return this.put(StoreKey.FAVORITE_SCENARIO, id);
  }

  async loadScenarioId(): Promise<string> {
    return await this.read(StoreKey.FAVORITE_SCENARIO);
  }
}
