import { NextRequest, NextResponse } from 'next/server';
import { backendFetchText } from '../../../../lib/backend';

/** CSV of the referrals list, with the same filters as the page. Proxied
 * through the admin session (the backend route needs the server-side ADMIN
 * JWT — see lib/backend.ts), like the leads export. */
export async function GET(request: NextRequest) {
  const qs = request.nextUrl.searchParams.toString();
  const csv = await backendFetchText(`/admin/referrals/export.csv${qs ? `?${qs}` : ''}`);
  const day = new Date().toISOString().slice(0, 10);
  return new NextResponse(csv, {
    headers: {
      'Content-Type': 'text/csv; charset=utf-8',
      'Content-Disposition': `attachment; filename="uniscope-referrals-${day}.csv"`,
    },
  });
}
