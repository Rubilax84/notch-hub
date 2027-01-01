/** How many links one address may ask for in a minute. */
export interface NewLinkLimit {
  allows(request: Request): Promise<boolean>;
}

/** What is used of Cloudflare's rate limiting binding. */
export interface RateLimit {
  limit(asked: { key: string }): Promise<{ success: boolean }>;
}

/** Without the binding, or when it fails, everybody passes: the limit of a day stands behind it. */
export class AddressLimit implements NewLinkLimit {
  readonly #binding: RateLimit | undefined;

  constructor(binding: RateLimit | undefined) {
    this.#binding = binding;
  }

  async allows(request: Request): Promise<boolean> {
    try {
      const answer = await this.#binding?.limit({ key: household(request.headers.get("cf-connecting-ip") ?? "") });
      return answer?.success ?? true;
    } catch {
      return true;
    }
  }
}

/** Whoever has one address of IPv6 has all that begin with the same four of its eight groups, and could take another one each time. */
function household(address: string): string {
  if (!address.includes(":")) return address;
  const [start, end] = address.split("::"), groups = start ? start.split(":") : [];
  if (end !== undefined) groups.push(...Array(Math.max(0, 8 - groups.length - (end ? end.split(":").length : 0))).fill("0"), ...(end ? end.split(":") : []));
  return groups.slice(0, 4).join(":");
}
