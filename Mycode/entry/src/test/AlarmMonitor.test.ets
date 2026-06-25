import { describe, it, expect } from '@ohos/hypium';
import { AlarmMonitor } from '../main/ets/alarm/AlarmMonitor';
import { HealthData } from '../main/ets/model/HealthData';

export default function alarmMonitorTest() {
  describe('AlarmMonitorTest', () => {
    it('should_trigger_heart_rate_alarm', 0, () => {
      const data: HealthData = {
        heartRate: 101,
        spo2: 98,
        timestamp: Date.now()
      };
      const state = AlarmMonitor.evaluate(data);
      expect(state.isActive).assertTrue();
      expect(state.level).assertEqual('warning');
      expect(state.reasons.length).assertEqual(1);
    });

    it('should_trigger_spo2_alarm', 0, () => {
      const data: HealthData = {
        heartRate: 80,
        spo2: 94,
        timestamp: Date.now()
      };
      const state = AlarmMonitor.evaluate(data);
      expect(state.isActive).assertTrue();
      expect(state.reasons.length).assertEqual(1);
    });

    it('should_be_normal_when_values_in_range', 0, () => {
      const data: HealthData = {
        heartRate: 78,
        spo2: 97,
        timestamp: Date.now()
      };
      const state = AlarmMonitor.evaluate(data);
      expect(state.isActive).assertFalse();
      expect(state.level).assertEqual('none');
      expect(state.reasons.length).assertEqual(0);
    });
  });
}
