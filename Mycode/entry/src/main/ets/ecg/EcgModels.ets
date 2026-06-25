export interface EcgPacket {
  type: string;
  sampleRate: number;
  durationSec: number;
  points: number[];
  timestamp: number;
}

export interface EcgAnalysisResult {
  isNormal: boolean;
  heartRate: number;
  rrStdDevMs: number;
  diagnosis: string;
}

export interface PeakDetectResult {
  peakIndexes: number[];
  rrIntervalsMs: number[];
  meanIntervalMs: number;
}

export interface EcgStartCommand {
  cmd: string;
  duration: number;
}

export interface EcgStartResponse {
  success: boolean;
  reason: string;
}

export interface DiagnosisDialogState {
  show: boolean;
  title: string;
  message: string;
  isNormal: boolean;
}
