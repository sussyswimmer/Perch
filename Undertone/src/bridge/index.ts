import type { Bridge } from "./types";
import { isPerch } from "./perch";

export type { Bridge } from "./types";

/** True inside Perch's web view, unless `?mock` asks for the mock anyway. */
export function inPerch(): boolean {
  return isPerch() && !new URLSearchParams(window.location.search).has("mock");
}

/** Perch's bridge inside the app, the mock in a plain browser or with `?mock`. */
export async function connect(): Promise<Bridge> {
  if (inPerch()) return (await import("./perch")).createPerchBridge();
  return (await import("./mock")).createMockBridge();
}
