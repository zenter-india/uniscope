import type { ConfigService } from '@nestjs/config';
import type { SupabaseClient } from '@supabase/supabase-js';
import { AvatarService } from './avatar.service.js';

function service(supabaseUrl: string): AvatarService {
  const config = { get: () => supabaseUrl } as unknown as ConfigService;
  return new AvatarService({} as SupabaseClient, config);
}

describe('AvatarService – everyone gets a picture', () => {
  const when = new Date('2026-12-09T00:00:00Z');

  it('draws the same face for the same user every time', () => {
    const s = service('');
    expect(s.configForUser('u-1')).toEqual(s.configForUser('u-1'));
    expect(s.configForUser('u-1')).not.toEqual(s.configForUser('u-2'));
  });

  it('only ever picks options the catalogue accepts', () => {
    const s = service('');
    for (const id of ['a', 'b', 'c', 'd', 'e']) {
      const cfg = s.configForUser(id);
      expect(s.validateConfig(cfg)).toEqual(cfg);
    }
  });

  it('serves a saved avatar from storage', () => {
    const url = service('https://x.supabase.co').publicUrl('u-1', '{}', when);
    expect(url).toContain('https://x.supabase.co/storage/v1/object/public/');
    expect(url).toContain('u-1.svg');
  });

  it('falls back to a path under the API when nothing is saved', () => {
    expect(service('https://x.supabase.co').publicUrl('u-1', null, when)).toBe(
      '/avatars/u-1.svg?v=0',
    );
  });

  it('falls back to the API path when storage is not configured', () => {
    expect(service('').publicUrl('u-1', '{}', when)).toBe(
      `/avatars/u-1.svg?v=${when.getTime()}`,
    );
  });
});
