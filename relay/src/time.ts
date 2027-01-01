/** The clock, so that a test can hold it. */
export interface Time {
  /** Seconds since 1970. */
  now(): number;
  wait(seconds: number): Promise<void>;
}
