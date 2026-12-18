const channelPattern = /^[a-zA-Z0-9_-]{1,64}$/;

Deno.serve(async (request: Request): Promise<Response> => {
  if (request.method !== 'GET' && request.method !== 'HEAD') {
    return new Response('Method not allowed', {
      status: 405,
      headers: { Allow: 'GET, HEAD' },
    });
  }

  const requestUrl = new URL(request.url);
  const channel = requestUrl.searchParams.get('channel') ?? 'verein-live';
  if (!channelPattern.test(channel)) {
    return new Response('Invalid live channel', { status: 400 });
  }

  const projectUrl = Deno.env.get('SUPABASE_URL');
  if (!projectUrl) {
    return new Response('Supabase project URL is not configured', {
      status: 500,
    });
  }

  const viewerUrl = new URL(
    `/storage/v1/object/public/live-tournament/${encodeURIComponent(channel)}/index.html`,
    projectUrl,
  );

  try {
    const viewerResponse = await fetch(viewerUrl, { cache: 'no-store' });
    if (!viewerResponse.ok) {
      return new Response('Die Live-Ansicht wurde noch nicht veröffentlicht.', {
        status: viewerResponse.status === 404 ? 404 : 502,
        headers: {
          'Content-Type': 'text/plain; charset=utf-8',
          'Cache-Control': 'no-store',
          'X-Content-Type-Options': 'nosniff',
        },
      });
    }

    const html = await viewerResponse.text();
    return new Response(request.method === 'HEAD' ? null : html, {
      status: 200,
      headers: {
        'Content-Type': 'text/html; charset=utf-8',
        'Cache-Control': 'no-store',
        'Content-Security-Policy': [
          "default-src 'none'",
          "script-src 'unsafe-inline'",
          "style-src 'unsafe-inline'",
          "connect-src 'self'",
          "img-src 'self' data:",
          "font-src 'self' data:",
          "base-uri 'none'",
          "form-action 'none'",
          "object-src 'none'",
          'frame-ancestors *',
        ].join('; '),
        'Referrer-Policy': 'no-referrer',
        'X-Content-Type-Options': 'nosniff',
      },
    });
  } catch (error) {
    console.error('Unable to serve live tournament viewer', error);
    return new Response('Die Live-Ansicht ist vorübergehend nicht verfügbar.', {
      status: 502,
      headers: {
        'Content-Type': 'text/plain; charset=utf-8',
        'Cache-Control': 'no-store',
        'X-Content-Type-Options': 'nosniff',
      },
    });
  }
});
