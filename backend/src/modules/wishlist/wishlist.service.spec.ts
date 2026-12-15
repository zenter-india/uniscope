import { BadRequestException } from '@nestjs/common';
import { UserRole } from '@prisma/client';
import { WishlistController } from './wishlist.controller.js';
import { WishlistService } from './wishlist.service.js';

describe('WishlistService.save', () => {
  const create = jest.fn();
  const findById = jest.fn();
  const service = new WishlistService(
    { savedMentor: { create } } as never,
    { findById } as never,
  );

  beforeEach(() => {
    create.mockReset().mockResolvedValue({});
    findById.mockReset().mockResolvedValue({});
  });

  it('saves another mentor', async () => {
    await expect(service.save('me', 'other')).resolves.toEqual({ saved: true });
    expect(create).toHaveBeenCalledWith({
      data: { aspirantId: 'me', mentorId: 'other' },
    });
  });

  it('refuses to save yourself', async () => {
    await expect(service.save('me', 'me')).rejects.toBeInstanceOf(
      BadRequestException,
    );
    expect(create).not.toHaveBeenCalled();
  });
});

describe('WishlistController roles', () => {
  it('lets aspirants and mentors keep a saved list', () => {
    const roles = Reflect.getMetadata(
      'roles',
      WishlistController,
    ) as UserRole[];
    expect(roles).toEqual(
      expect.arrayContaining([UserRole.ASPIRANT, UserRole.MENTOR]),
    );
  });
});
