// Photos and files added on centmemo.com, by the same rules as the apps (Item 10):
// a picture is re-encoded as a JPEG no longer than 1600 px, so no location or camera
// details leave with it; a PDF is kept as it is. 5 MB is the private bucket's limit.
(function (root) {
  const MAX_BYTES = 5 * 1024 * 1024, MAX_SIDE = 1600;
  const PHOTO_ACCEPT = 'image/*', FILE_ACCEPT = 'application/pdf,image/*';

  /** What to do with a chosen file, or the sentence that says why it can't be kept. */
  function plan(file, kind) {
    const pdf = file.type === 'application/pdf' || (!file.type && /\.pdf$/i.test(file.name));
    if (kind === 'file' && pdf) {
      if (file.size > MAX_BYTES) return { error: 'That PDF is larger than 5 MB.' };
      return { ext: 'pdf', type: 'application/pdf', encode: false };
    }
    if (!/^image\//.test(file.type)) return { error: kind === 'file' ? 'Choose a PDF or a picture.' : 'Choose a picture.' };
    return { ext: 'jpg', type: 'image/jpeg', encode: true };
  }

  /** The size a picture is kept at: never larger than it came, never longer than 1600 px. */
  function fit(width, height) {
    const k = Math.min(1, MAX_SIDE / Math.max(width, height));
    return { width: Math.max(1, Math.round(width * k)), height: Math.max(1, Math.round(height * k)) };
  }

  /** A fresh JPEG of the picture, turned the way it was taken, with nothing else from the original. */
  async function jpeg(file) {
    const bitmap = await createImageBitmap(file, { imageOrientation: 'from-image' });
    const size = fit(bitmap.width, bitmap.height);
    const canvas = document.createElement('canvas');
    canvas.width = size.width; canvas.height = size.height;
    const g = canvas.getContext('2d');
    g.fillStyle = '#fff';  // a transparent picture would turn black
    g.fillRect(0, 0, size.width, size.height);
    g.drawImage(bitmap, 0, 0, size.width, size.height);
    bitmap.close();
    return new Promise((done, fail) => canvas.toBlob((b) => (b ? done(b) : fail(new Error('encode'))), 'image/jpeg', 0.85));
  }

  /** { kind, blob, ext, type, caption } ready to keep; throws the sentence to show. */
  async function prepare(file, kind) {
    const p = plan(file, kind);
    if (p.error) throw new Error(p.error);
    let blob = file;
    if (p.encode) {
      try { blob = await jpeg(file); } catch (_) { throw new Error('This browser can’t read that picture.'); }
      if (blob.size > MAX_BYTES) throw new Error('That picture is larger than 5 MB.');
    }
    // A file is listed by its name, as on the iPhone; a photo's words are the person's to write.
    return { kind, blob, ext: p.ext, type: p.type, caption: kind === 'file' ? file.name.slice(0, 500) : '' };
  }

  const api = { MAX_BYTES, MAX_SIDE, PHOTO_ACCEPT, FILE_ACCEPT, plan, fit, prepare };
  root.CentAttach = api;
  if (typeof module === 'object' && module.exports) module.exports = api;
})(typeof globalThis !== 'undefined' ? globalThis : this);
