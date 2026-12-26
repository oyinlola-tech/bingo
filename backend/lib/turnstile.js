// Only the server controls whether the optional challenge is required.
export function turnstileEnabled() {
  return process.env.BINGO_DATABASE_MODE === 'postgres' || process.env.BINGO_TURNSTILE_ENABLED !== 'false';
}
