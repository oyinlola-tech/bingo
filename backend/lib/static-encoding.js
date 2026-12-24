// Serve build-time compressed Godot assets without compressing on each request.
export function acceptsGzip(header = '') {
  const entries = String(header).toLowerCase().split(',').map(part => part.trim().split(';'));
  const quality = name => {
    const entry = entries.find(([coding]) => coding.trim() === name);
    if (!entry) return undefined;
    const parameter = entry.slice(1).find(value => value.trim().startsWith('q='));
    if (!parameter) return 1;
    const q = Number(parameter.trim().slice(2));
    return Number.isFinite(q) && q >= 0 && q <= 1 ? q : 0;
  };
  return (quality('gzip') ?? quality('*') ?? 0) > 0;
}
