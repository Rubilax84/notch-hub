/** Nothing that the relay answers may be kept on the way. */
const headers = { "cache-control": "no-store" };

export const bare = (status: number): Response => new Response(null, { status, headers });

export const json = (value: unknown, status = 200): Response => Response.json(value, { status, headers });
