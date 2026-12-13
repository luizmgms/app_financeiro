'use strict';

const SHARE_CACHE_NAME = 'fc-share-target-v1';
const SHARE_CACHE_KEY = '/__fc_shared_receipt__';
const SHARE_META_KEY = '/__fc_shared_receipt_meta__';
const MAX_SHARED_RECEIPT_BYTES = 4500 * 1024;

function inferShareMimeType(fileName, declaredType) {
  const declared = (declaredType || '').trim().toLowerCase();
  if (declared === 'image/jpg') return 'image/jpeg';
  if (
    declared === 'image/jpeg' ||
    declared === 'image/png' ||
    declared === 'image/webp' ||
    declared === 'application/pdf'
  ) {
    return declared;
  }

  const normalizedName = (fileName || '').trim().toLowerCase();
  const dotIndex = normalizedName.lastIndexOf('.');
  const ext = dotIndex >= 0 ? normalizedName.slice(dotIndex + 1) : '';
  if (ext === 'pdf') return 'application/pdf';
  if (ext === 'png') return 'image/png';
  if (ext === 'webp') return 'image/webp';
  if (ext === 'jpg' || ext === 'jpeg') return 'image/jpeg';

  if (declared.startsWith('image/')) {
    return declared === 'image/*' ? 'image/jpeg' : declared;
  }
  return '';
}

async function storeShareResult({
  bytes = null,
  mimeType = '',
  fileName = '',
  error = '',
}) {
  const cache = await caches.open(SHARE_CACHE_NAME);
  await cache.put(
    SHARE_META_KEY,
    new Response(
      JSON.stringify({
        mimeType,
        fileName,
        error,
        timestamp: Date.now(),
      }),
      {
        headers: {
          'Content-Type': 'application/json; charset=utf-8',
        },
      }
    )
  );

  if (bytes && !error) {
    await cache.put(
      SHARE_CACHE_KEY,
      new Response(bytes, {
        headers: {
          'Content-Type': mimeType || 'application/octet-stream',
        },
      })
    );
  } else {
    await cache.delete(SHARE_CACHE_KEY);
  }
}

async function handleShareTargetPost(event) {
  try {
    const formData = await event.request.formData();
    let sharedFile = formData.get('receipt');
    if (!(sharedFile instanceof File)) {
      for (const entry of formData.values()) {
        if (entry instanceof File && entry.size > 0) {
          sharedFile = entry;
          break;
        }
      }
    }

    if (!(sharedFile instanceof File) || sharedFile.size <= 0) {
      await storeShareResult({
        error: 'Nenhum comprovante válido foi recebido pelo compartilhamento.',
      });
      return Response.redirect('/?shared_receipt=1', 303);
    }

    const fileName = (sharedFile.name || '').trim();
    const mimeType = inferShareMimeType(fileName, sharedFile.type);
    if (!mimeType) {
      await storeShareResult({
        error:
          'Formato não suportado. Envie uma imagem (JPG, PNG, WEBP) ou PDF.',
      });
      return Response.redirect('/?shared_receipt=1', 303);
    }

    if (sharedFile.size > MAX_SHARED_RECEIPT_BYTES) {
      await storeShareResult({
        error: 'O comprovante compartilhado excede o limite de 4,5 MB.',
      });
      return Response.redirect('/?shared_receipt=1', 303);
    }

    const buffer = await sharedFile.arrayBuffer();
    if (!buffer || buffer.byteLength <= 0) {
      await storeShareResult({
        error: 'Não foi possível ler o comprovante compartilhado.',
      });
      return Response.redirect('/?shared_receipt=1', 303);
    }

    await storeShareResult({
      bytes: buffer,
      mimeType,
      fileName:
        fileName ||
        (mimeType === 'application/pdf' ? 'comprovante.pdf' : 'comprovante.jpg'),
    });
    return Response.redirect('/?shared_receipt=1', 303);
  } catch (_) {
    try {
      await storeShareResult({
        error: 'Não foi possível processar o comprovante compartilhado.',
      });
    } catch (_) {}
    return Response.redirect('/?shared_receipt=1', 303);
  }
}

self.addEventListener('fetch', function (event) {
  if (event.request.method !== 'POST') return;
  const requestUrl = new URL(event.request.url);
  if (
    requestUrl.origin === self.location.origin &&
    requestUrl.pathname === '/share-target'
  ) {
    event.respondWith(handleShareTargetPost(event));
  }
});

self.addEventListener('activate', function (event) {
  event.waitUntil(self.clients.claim());
});

importScripts('flutter_service_worker.js' + self.location.search);
