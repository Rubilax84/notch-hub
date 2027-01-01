/** The body of a request, or null if it is longer than `most`. Never holds more than that and one piece of it. */
export async function readBody(request: Request, most: number): Promise<Uint8Array | null> {
  if (Number(request.headers.get("content-length") ?? 0) > most) return null;
  const all = new Uint8Array(most);
  let length = 0;
  for await (const piece of (request.body ?? []) as AsyncIterable<Uint8Array>) {
    if (length + piece.length > most) return null; // leaving the loop cancels the rest
    all.set(piece, length);
    length += piece.length;
  }
  return all.subarray(0, length);
}
