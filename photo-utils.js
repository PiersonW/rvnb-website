// Shared photo resizing for RVnB uploads (admin page). Same as the copies in
// list-your-lot.html and host-dashboard.html: longest side 1280px, JPEG 0.75.
(function(){
  window.compressImage = function(file, maxDimension = 1280, quality = 0.75){
    // Shrinks a photo in the browser before upload: longest side 1280px, JPEG.
    // createImageBitmap decodes more formats (and honors EXIF rotation) than
    // <img>; fall back to <img> for older browsers.
    const draw = (source, w, h) => new Promise((resolve, reject) => {
      let width = w, height = h;
      if(width > maxDimension || height > maxDimension){
        const scale = maxDimension / Math.max(width, height);
        width = Math.round(width * scale);
        height = Math.round(height * scale);
      }
      const canvas = document.createElement('canvas');
      canvas.width = width;
      canvas.height = height;
      canvas.getContext('2d').drawImage(source, 0, 0, width, height);
      canvas.toBlob((blob) => {
        if(!blob){ reject(new Error('Image compression failed')); return; }
        // Already small and smaller than our version? Keep the original JPEG.
        if(file.type === 'image/jpeg' && file.size <= blob.size && w <= maxDimension && h <= maxDimension){
          resolve(file); return;
        }
        resolve(new File([blob], file.name.replace(/\.[^.]+$/, '') + '.jpg', { type: 'image/jpeg' }));
      }, 'image/jpeg', quality);
    });
    if(window.createImageBitmap){
      return createImageBitmap(file, { imageOrientation: 'from-image' })
        .then(bmp => draw(bmp, bmp.width, bmp.height))
        .catch(() => viaImg());
    }
    return viaImg();
    function viaImg(){
      return new Promise((resolve, reject) => {
        const url = URL.createObjectURL(file);
        const img = new Image();
        img.onload = () => { URL.revokeObjectURL(url); draw(img, img.naturalWidth, img.naturalHeight).then(resolve, reject); };
        img.onerror = () => { URL.revokeObjectURL(url); reject(new Error('Could not read image file')); };
        img.src = url;
      });
    }
  };
})();
