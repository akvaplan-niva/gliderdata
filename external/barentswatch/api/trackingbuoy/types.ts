export interface BwBuoyMessage {
  vendorId: string;

  vendorBuoyId: string;

  messageTime: string;

  latitude: number;

  longitude: number;
}

export interface SlocumGeoMessage {
  id: string;
  platform: string;
  mission: string;
  type: string;
  time: Date;
  filename: string;
  latitude: number;
  longitude: number;
  message: Xbd;
}

interface Xbd {
  [key: string]: string | number | undefined;
}

