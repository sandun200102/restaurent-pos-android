const maxUploadSize = 5 * 1024 * 1024;
const localImageLimit = 250_000;
const extensions = new Map([
  ['image/jpeg', 'jpg'],
  ['image/png', 'png'],
  ['image/webp', 'webp'],
]);

function validatePhoto(file) {
  if (!extensions.has(file.type) || !file.size || file.size > maxUploadSize) {
    throw new Error('Choose a JPG, PNG or WebP image up to 5 MB.');
  }
}

function loadPhoto(file) {
  validatePhoto(file);
  const url = URL.createObjectURL(file);
  const image = new Image();
  return new Promise((resolve, reject) => {
    image.onload = () => resolve(image);
    image.onerror = () => reject(new Error('This image could not be opened.'));
    image.src = url;
  }).finally(() => URL.revokeObjectURL(url));
}

export async function previewProductPhoto(file, container) {
  const original = container.querySelector('img:not(.selected-photo), .image-placeholder');
  if (!file) {
    container.querySelector('.selected-photo')?.remove();
    if (original) original.hidden = false;
    return;
  }
  const image = await loadPhoto(file);
  if (container.querySelector('input[type=file]').files[0] !== file) return;
  // A canvas thumbnail keeps the preview usable after the temporary URL is revoked.
  image.src = compactPhoto(image);
  image.alt = 'Selected product photo';
  image.className = 'selected-photo';
  container.querySelector('.selected-photo')?.remove();
  if (original) original.hidden = true;
  container.prepend(image);
}

function compactPhoto(image) {
  const canvas = document.createElement('canvas');
  const scale = Math.min(1, 640 / Math.max(image.naturalWidth, image.naturalHeight));
  canvas.width = Math.max(1, Math.round(image.naturalWidth * scale));
  canvas.height = Math.max(1, Math.round(image.naturalHeight * scale));
  const context = canvas.getContext('2d');
  context.drawImage(image, 0, 0, canvas.width, canvas.height);
  let data = canvas.toDataURL('image/webp', 0.82);
  if (data.length > localImageLimit) {
    canvas.width = Math.max(1, Math.floor(canvas.width / 2));
    canvas.height = Math.max(1, Math.floor(canvas.height / 2));
    context.drawImage(image, 0, 0, canvas.width, canvas.height);
    data = canvas.toDataURL('image/webp', 0.72);
  }
  if (data.length > localImageLimit) throw new Error('Image is too large for local storage.');
  return data;
}

export async function saveProductPhoto(file, productId, supabase) {
  const image = await loadPhoto(file);
  if (!supabase) {
    if (file.size > localImageLimit) return compactPhoto(image);
    return new Promise((resolve, reject) => {
      const reader = new FileReader();
      reader.onload = () => resolve(reader.result);
      reader.onerror = () => reject(new Error('This image could not be read.'));
      reader.readAsDataURL(file);
    });
  }
  const bucket = supabase.storage.from('product-images');
  const path = productId + '/' + crypto.randomUUID() + '.' + extensions.get(file.type);
  const { error } = await bucket.upload(path, file, { contentType: file.type });
  if (error && /bucket not found|row.level security/i.test(error.message)) {
    throw new Error('Product image upload failed. Check the product-images bucket and Admin/Manager upload policy in Supabase.');
  }
  if (error) throw new Error('Product image upload failed: ' + error.message);
  const { publicUrl } = bucket.getPublicUrl(path).data;
  const check = new Image();
  await new Promise((resolve, reject) => {
    check.onload = resolve;
    check.onerror = () => reject(new Error('Uploaded photo is unavailable. Check that the product-images bucket is public.'));
    check.src = publicUrl;
  });
  return publicUrl;
}
