import { ArgumentMetadata, ValidationPipe } from '@nestjs/common';
import { AdminUpdateUserDto } from './admin-update-user.dto';

// The same pipe options as main.ts: unknown fields are rejected, not ignored.
const pipe = new ValidationPipe({
  whitelist: true,
  forbidNonWhitelisted: true,
  transform: true,
  transformOptions: { enableImplicitConversion: true },
});
const meta: ArgumentMetadata = { type: 'body', metatype: AdminUpdateUserDto };

describe('AdminUpdateUserDto', () => {
  it('still accepts an ordinary admin edit', async () => {
    await expect(
      pipe.transform({ displayName: 'Steady Raven' }, meta),
    ).resolves.toMatchObject({ displayName: 'Steady Raven' });
  });

  // Only one account is ever official and it is set in the database, so an
  // admin edit must not be able to switch it on or off.
  it('rejects isOfficial: nothing in the admin panel can toggle it', async () => {
    await expect(
      pipe.transform({ isOfficial: true }, meta),
    ).rejects.toMatchObject({
      response: { message: ['property isOfficial should not exist'] },
    });
  });
});
