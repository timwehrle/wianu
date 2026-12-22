interface Attempt {
	count: number;
	pending: number;
	until: number;
}

export class LoginAttempts {
	private readonly attempts = new Map<string, Attempt>();
	private lastCleanup = 0;

	begin(client: string, now = Date.now()): Attempt | undefined {
		let attempt = this.attempts.get(client);

		if (attempt && attempt.until <= now) {
			this.attempts.delete(client);
			attempt = undefined;
		}

		if (!attempt) {
			if (now - this.lastCleanup >= 60_000) {
				for (const [key, value] of this.attempts) {
					if (value.until <= now) {
						this.attempts.delete(key);
					}
				}

				this.lastCleanup = now;
			}

			if (this.attempts.size >= 10_000) {
				return undefined;
			}

			attempt = { count: 0, pending: 0, until: now + 15 * 60_000 };
			this.attempts.set(client, attempt);
		}

		if (attempt.count >= 5) {
			return undefined;
		}

		attempt.count++;
		attempt.pending++;

		return attempt;
	}

	finish(client: string, attempt: Attempt, valid: boolean): void {
		attempt.pending--;

		if (
			valid &&
			attempt.pending === 0 &&
			this.attempts.get(client) === attempt
		) {
			this.attempts.delete(client);
		}
	}
}
