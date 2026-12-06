import type { NowPlaying } from "../../contract/contract";
import type { ArgsOf, Bridge, Command, Event, Events, ResultOf, Unlisten } from "./types";

/**
 * The bridge inside Perch. Perch (DesktopLyrics.swift) shows this page in a web view on the
 * desktop and plays the part of Undertone's Rust core: it answers the commands the overlay sends
 * and reports the song, its lyrics and the settings.
 *
 * Commands go through the message handler "perchLyrics", which answers with JSON text. Events
 * come in through window.__perchLyrics.emit, which Perch calls.
 */
interface PerchHandler {
  postMessage(message: unknown): Promise<unknown>;
}

interface PerchHooks {
  emit(event: string, payload: unknown): void;
  art(id: string, dataUrl: string): void;
}

type PerchWindow = Window & {
  webkit?: { messageHandlers?: { perchLyrics?: PerchHandler } };
  __perchLyrics?: PerchHooks;
};

/**
 * A track as Perch sends it. The cover is long and the track is sent about once a second, so
 * Perch sends the cover once, under an id, and each track names the id.
 */
type WireTrack = Omit<NowPlaying, "artwork"> & { artworkId: string | null };

/** How many covers the page keeps. The song before and the song after are enough. */
const COVERS_MAX = 4;

function handler(): PerchHandler | null {
  return (window as PerchWindow).webkit?.messageHandlers?.perchLyrics ?? null;
}

/** True inside Perch's web view. */
export function isPerch(): boolean {
  return handler() !== null;
}

export function createPerchBridge(): Bridge {
  const port = handler();
  if (!port) throw new Error("Perch's message handler is missing");
  const listeners = new Map<string, Set<(payload: unknown) => void>>();
  const covers = new Map<string, string>();
  /** Events are delivered in the order they came in, also when one waits for its cover. */
  let queue: Promise<void> = Promise.resolve();

  const ask = async (command: string, args: unknown): Promise<unknown> => {
    const answer = await port.postMessage({ command, args: args ?? null });
    return typeof answer === "string" ? (JSON.parse(answer) as unknown) : null;
  };

  const keep = (id: string, dataUrl: string): void => {
    covers.delete(id);
    covers.set(id, dataUrl);
    while (covers.size > COVERS_MAX) {
      const oldest = covers.keys().next().value;
      if (oldest === undefined) break;
      covers.delete(oldest);
    }
  };

  /** Puts the cover back into a track. Asks Perch for a cover this page does not have. */
  const track = async (wire: WireTrack | null): Promise<NowPlaying | null> => {
    if (!wire) return null;
    const { artworkId, ...rest } = wire;
    if (artworkId === null || artworkId === undefined) return { ...rest, artwork: null };
    if (!covers.has(artworkId)) {
      const found = await ask("get_artwork", { id: artworkId }).catch(() => null);
      if (typeof found === "string") keep(artworkId, found);
    }
    return { ...rest, artwork: covers.get(artworkId) ?? null };
  };

  const deliver = (event: string, payload: unknown): void => {
    for (const listener of listeners.get(event) ?? []) {
      try {
        listener(payload);
      } catch (error) {
        console.error(error);
      }
    }
  };

  (window as PerchWindow).__perchLyrics = {
    emit(event, payload) {
      queue = queue
        .then(async () => deliver(event, event === "now-playing" ? await track(payload as WireTrack | null) : payload))
        .catch(() => undefined);
    },
    art: keep,
  };

  return {
    kind: "perch",
    async invoke<C extends Command>(command: C, ...args: ArgsOf<C>): Promise<ResultOf<C>> {
      const answer = await ask(command, args[0]);
      if (command === "get_now_playing") return (await track(answer as WireTrack | null)) as ResultOf<C>;
      return answer as ResultOf<C>;
    },
    listen<E extends Event>(event: E, listener: (payload: Events[E]) => void): Promise<Unlisten> {
      const set = listeners.get(event) ?? new Set<(payload: unknown) => void>();
      listeners.set(event, set);
      const entry = listener as (payload: unknown) => void;
      set.add(entry);
      return Promise.resolve(() => {
        set.delete(entry);
      });
    },
  };
}
