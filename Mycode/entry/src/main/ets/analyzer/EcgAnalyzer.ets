import { EcgAnalysisResult, PeakDetectResult } from '../ecg/EcgModels';

export class EcgAnalyzer {
  static analyze(ecgData: number[], sampleRate: number): EcgAnalysisResult {
    if (ecgData.length < sampleRate * 5) {
      return {
        isNormal: false,
        heartRate: 0,
        rrStdDevMs: 0,
        diagnosis: '分析失败，请重试'
      };
    }
    const detect = EcgAnalyzer.detectPeaks(ecgData, sampleRate);
    if (detect.rrIntervalsMs.length < 2 || detect.meanIntervalMs <= 0) {
      return {
        isNormal: false,
        heartRate: 0,
        rrStdDevMs: 0,
        diagnosis: '分析失败，请重试'
      };
    }

    const heartRate = Math.round(60000 / detect.meanIntervalMs);
    const rrStdDevMs = Math.round(EcgAnalyzer.calculateStdDev(detect.rrIntervalsMs));
    const normalRate = heartRate >= 60 && heartRate <= 100;
    const normalRhythm = rrStdDevMs < 50;
    const isNormal = normalRate && normalRhythm;

    return {
      isNormal,
      heartRate,
      rrStdDevMs,
      diagnosis: isNormal ? '心电图正常，无需担忧' : '心电图异常，请及时咨询医生'
    };
  }

  private static detectPeaks(data: number[], sampleRate: number): PeakDetectResult {
    const peaks: number[] = [];
    const minDistance = Math.floor(sampleRate * 0.32);
    let lastPeak = -minDistance;
    const threshold = 2.2;

    for (let i = 1; i < data.length - 1; i++) {
      const isPeak = data[i] > data[i - 1] && data[i] > data[i + 1] && data[i] > threshold;
      if (!isPeak) {
        continue;
      }
      if (i - lastPeak < minDistance) {
        if (peaks.length > 0 && data[i] > data[peaks[peaks.length - 1]]) {
          peaks[peaks.length - 1] = i;
          lastPeak = i;
        }
        continue;
      }
      peaks.push(i);
      lastPeak = i;
    }

    const rrIntervalsMs: number[] = [];
    for (let j = 1; j < peaks.length; j++) {
      const sampleDiff = peaks[j] - peaks[j - 1];
      rrIntervalsMs.push(sampleDiff * (1000 / sampleRate));
    }

    const meanIntervalMs = rrIntervalsMs.length > 0
      ? rrIntervalsMs.reduce((a: number, b: number) => a + b, 0) / rrIntervalsMs.length
      : 0;

    return {
      peakIndexes: peaks,
      rrIntervalsMs,
      meanIntervalMs
    };
  }

  private static calculateStdDev(values: number[]): number {
    if (values.length === 0) {
      return 0;
    }
    const mean = values.reduce((a: number, b: number) => a + b, 0) / values.length;
    const variance = values
      .map((v: number) => Math.pow(v - mean, 2))
      .reduce((a: number, b: number) => a + b, 0) / values.length;
    return Math.sqrt(variance);
  }
}
