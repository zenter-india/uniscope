import { CustomDegreesService } from './custom-degrees.service';

describe('listExistingForAdmin', () => {
  const svc = (approved: string[]) =>
    new CustomDegreesService({
      customDegree: {
        findMany: jest.fn().mockResolvedValue(approved.map((name) => ({ name }))),
      },
    } as never);

  it('lists built-in plus approved courses, once each, A-Z, without "Others"', async () => {
    const names = await svc(['B.Pharm', 'bds']).listExistingForAdmin('Dental');
    expect(names).toEqual(['B.Pharm', 'BDS', 'Doctorate', 'Higher Secondary (12th)', 'MDS']);
  });

  it('returns nothing for the parking stream or an unknown one', async () => {
    expect(await svc([]).listExistingForAdmin('Others')).toEqual([]);
    expect(await svc([]).listExistingForAdmin('')).toEqual([]);
  });
});
