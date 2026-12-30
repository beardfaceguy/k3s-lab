(function () {
  const canvas = document.getElementById('static-canvas');
  const ctx    = canvas.getContext('2d');
  const FPS        = 24;
  const PIXEL_SIZE = 4; // each grain = 4×4 CSS px, consistent across DPI
  const INTERVAL = 1000 / FPS;

  function resize() {
    canvas.width  = Math.ceil(window.innerWidth  / PIXEL_SIZE);
    canvas.height = Math.ceil(window.innerHeight / PIXEL_SIZE);
  }
  resize();
  window.addEventListener('resize', resize);

  let lastTime = 0;

  function drawFrame(timestamp) {
    if (timestamp - lastTime >= INTERVAL) {
      lastTime = timestamp;

      const w = canvas.width;
      const h = canvas.height;
      const imageData = ctx.createImageData(w, h);
      const data = imageData.data;

      for (let i = 0; i < data.length; i += 4) {
        const v = Math.random() * 255;
        data[i]     = v * 0.08;   // R
        data[i + 1] = v * 0.85;   // G — dominant green
        data[i + 2] = v * 0.12;   // B
        data[i + 3] = 18;          // alpha ~7%
      }

      ctx.putImageData(imageData, 0, 0);
    }

    requestAnimationFrame(drawFrame);
  }

  requestAnimationFrame(drawFrame);
})();
