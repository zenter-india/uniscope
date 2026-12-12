import { NextRequest, NextResponse } from 'next/server';
import { backendFetchText } from '../../../../lib/backend';
import { backendQuery, parseParams } from '../params';

const BOM = String.fromCharCode(0xfeff);

/** Proxies the CSV export through the admin session (the backend endpoint
 * needs the ADMIN token that only exists server-side). The file holds exactly
 * the list the page shows, because both read the same checked filters. */
export async function GET(request: NextRequest) {
  const p = parseParams(Object.fromEntries(request.nextUrl.searchParams));
  const path = p.side === 'mentors' ? 'mentors' : 'aspirants';
  const name = `uniscope-top-${p.limit}-${p.side}.csv`;
  try {
    const csv = await backendFetchText(`/admin/insights/${path}/export?${backendQuery(p)}`);
    // Reading the response as text drops the byte-order mark Excel needs.
    return new NextResponse(csv.startsWith(BOM) ? csv : `${BOM}${csv}`, {
      headers: {
        'Content-Type': 'text/csv; charset=utf-8',
        'Content-Disposition': `attachment; filename="${name}"`,
      },
    });
  } catch (e) {
    return new NextResponse(
      e instanceof Error ? e.message : 'The export is unavailable right now.',
      { status: 502 },
    );
  }
}
