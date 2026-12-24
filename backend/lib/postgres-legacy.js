// PostgreSQL 10 lacks pgcrypto on some shared hosts. Only the trusted Node
// server supplies UUIDs, using the operating system's cryptographic RNG.
import { randomUUID } from 'node:crypto';

export const migrationLock = '624702310118322401';
export function legacySql(sql) {
  return sql
    .replace(/^create extension if not exists pgcrypto with schema extensions;\s*$/gim, '')
    .replace(/execute function/gi, 'execute procedure')
    .replace(/\bgen_random_uuid\(\)/g, 'public.bingo_uuid()')
    .replace(/extensions\.gen_random_bytes\(6\)/g,
      "decode(substr(replace(public.bingo_uuid()::text,'-',''),1,12),'hex')")
    .replace(/\bhashtextextended\(/g, 'public.bingo_lock_key(');
}

export const legacyHelpers = `
create function public.bingo_uuid() returns uuid
language plpgsql volatile set search_path='' as $$
declare ids text := current_setting('bingo.random_ids',true); id text;
begin
 if ids is null or length(ids)<36 then raise exception 'Secure random IDs unavailable'; end if;
 id := substr(ids,1,36);
 perform set_config('bingo.random_ids',substr(ids,38),true);
 return id::uuid;
end $$;
create function public.bingo_lock_key(value text, seed bigint) returns bigint
language sql immutable strict set search_path='' as $$
 select ('x'||substr(md5(value||':'||seed::text),1,16))::bit(64)::bigint
$$;
revoke execute on function public.bingo_uuid(),public.bingo_lock_key(text,bigint) from public;
`;

export async function prepareClient(client, version) {
  if (version >= 130000) return;
  const query = client.query.bind(client);
  client.clearBingoRandom = () => query("select set_config('bingo.random_ids','',false)");
  client.query = async (sql, values) => {
    // Transaction control must work even after a failed statement.
    if (!/^(begin|commit|rollback|listen|unlisten)\b/i.test(String(sql).trim())) {
      const ids = Array.from({ length: 16 }, () => randomUUID()).join(',');
      await query("select set_config('bingo.random_ids',$1,false)", [ids]);
    }
    return query(sql, values);
  };
}
