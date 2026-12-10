import { Global, Module } from '@nestjs/common';
import { AvatarController } from './avatar.controller.js';
import { AvatarService } from './avatar.service.js';

/** Global because avatars are attached to users, mentors and sessions —
 * almost every response projection needs to resolve an avatar URL. */
@Global()
@Module({
  controllers: [AvatarController],
  providers: [AvatarService],
  exports: [AvatarService],
})
export class AvatarModule {}
