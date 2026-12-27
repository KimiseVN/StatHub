// The Home Screen app cannot receive a link from the camera, which opens the
// browser. It reads the QR code itself, from a photo: a page served over HTTP
// may not show a live camera.
(() => {
  const form = document.querySelector("#app-pair");
  const scan = document.querySelector("#app-pair-scan");
  const photo = document.querySelector("#app-pair-photo");
  if (!form || !scan || !photo) return;

  // The reader is large, so it is loaded only when somebody scans.
  let loading;
  const reader = () => window.jsQR ? Promise.resolve(window.jsQR) : loading ||= new Promise((resolve, reject) => {
    const script = document.createElement("script");
    script.src = "/jsqr.js";
    script.onload = () => resolve(window.jsQR);
    script.onerror = () => { loading = undefined; script.remove(); reject(new Error("reader")); };
    document.head.append(script);
  });

  const picture = file => new Promise((resolve, reject) => {
    const image = new Image();
    const address = URL.createObjectURL(file);
    image.onload = () => { URL.revokeObjectURL(address); resolve(image); };
    image.onerror = () => { URL.revokeObjectURL(address); reject(new Error("picture")); };
    image.src = address;
  });

  // A code fills only part of a photo, and one size may read where another does
  // not: a photo of a screen has moiré that shrinking removes.
  const read = (decode, image) => {
    const canvas = document.createElement("canvas");
    const context = canvas.getContext("2d", { willReadFrequently: true });
    for (const longest of [1200, 800, 1800, 500]) {
      const scale = Math.min(1, longest / Math.max(image.naturalWidth, image.naturalHeight));
      canvas.width = Math.max(1, Math.round(image.naturalWidth * scale));
      canvas.height = Math.max(1, Math.round(image.naturalHeight * scale));
      context.drawImage(image, 0, 0, canvas.width, canvas.height);
      const found = decode(context.getImageData(0, 0, canvas.width, canvas.height).data, canvas.width, canvas.height);
      if (found?.data) return found.data;
    }
    return "";
  };

  const say = key => {
    const error = document.querySelector("#app-pair-error");
    error.textContent = key ? language.text(key) : "";
  };

  scan.addEventListener("click", () => photo.click());
  photo.addEventListener("change", async () => {
    const file = photo.files?.[0];
    // So that the same photo can be chosen again.
    photo.value = "";
    if (!file || scan.disabled) return;
    scan.disabled = true;
    say("appPairReading");
    let link = "";
    try {
      link = read(await reader(), await picture(file));
    } catch { /* Shown as a code that could not be read. */ }
    scan.disabled = false;
    if (!link) return say("appPairNoCode");
    say("");
    document.querySelector("#app-pair-link").value = link;
    // The form checks the link, as it does for a pasted one.
    form.querySelector('button[type="submit"]').click();
  });
})();
