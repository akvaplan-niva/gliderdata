export type BwClientCredentials = Record<string, string>;

export type BwScope = "api" | "ais";

export interface BwTokenMessage {
  access_token: string;
  expires_in: number;
  token_type: string;
  scope?: BwScope;
}
