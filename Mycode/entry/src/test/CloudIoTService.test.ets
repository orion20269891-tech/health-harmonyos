import { describe, it, expect } from '@ohos/hypium';
import { CloudIoTService } from '../main/ets/service/CloudIoTService';

export default function cloudIotServiceTest() {
  describe('CloudIoTServiceTest', () => {
    it('should_parse_valid_cloud_payload', 0, () => {
      const service = new CloudIoTService();
      const data = service.parseCloudPayload({
        serviceId: 's1',
        data: {
          HR: 80,
          Spo2: 98,
          E: 1.23
        }
      });

      expect(!!data).assertTrue();
      expect((data as HealthDataLike).heartRate).assertEqual(80);
      expect((data as HealthDataLike).spo2).assertEqual(98);
      expect((data as HealthDataLike).dataSource).assertEqual('cloud');
    });

    it('should_reject_invalid_service_id', 0, () => {
      const service = new CloudIoTService();
      const data = service.parseCloudPayload({
        serviceId: 'other',
        data: {
          HR: 80,
          Spo2: 98,
          E: 1.23
        }
      });

      expect(data === null).assertTrue();
    });

    it('should_reject_payload_missing_spo2', 0, () => {
      const service = new CloudIoTService();
      const data = service.parseCloudPayload({
        serviceId: 's1',
        data: {
          HR: 80,
          E: 0
        }
      });

      expect(data === null).assertTrue();
    });
  });
}

interface HealthDataLike {
  heartRate: number;
  spo2: number;
  dataSource: string;
}
