interface AppTheme {
  primaryBlue: string;
  alertRed: string;
  safeGreen: string;
  pageBg: string;
  cardBg: string;
  textPrimary: string;
  textSecondary: string;
  warningBg: string;
}

interface AppLayout {
  pagePadding: number;
  cardRadius: number;
  cardGap: number;
  titleFont: number;
  metricValueFont: number;
  metricUnitFont: number;
  normalTextFont: number;
  smallTextFont: number;
}

interface AppLimits {
  heartRateHigh: number;
  spo2Low: number;
}

export const APP_THEME: AppTheme = {
  primaryBlue: '#2E6BFF',
  alertRed: '#E53935',
  safeGreen: '#1E9E64',
  pageBg: '#F6F5F0',
  cardBg: '#FFFFFF',
  textPrimary: '#1F1F1F',
  textSecondary: '#666666',
  warningBg: '#FFE8E6'
};

export const APP_LAYOUT: AppLayout = {
  pagePadding: 16,
  cardRadius: 20,
  cardGap: 12,
  titleFont: 18,
  metricValueFont: 44,
  metricUnitFont: 20,
  normalTextFont: 16,
  smallTextFont: 14
};

export const APP_LIMITS: AppLimits = {
  heartRateHigh: 100,
  spo2Low: 95
};

export const CHART_WINDOW_MS_1H = 60 * 60 * 1000;
export const CHART_WINDOW_MS_24H = 24 * 60 * 60 * 1000;
