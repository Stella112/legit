// Highlights, in the table of contents, the last section whose heading has scrolled past the nav.
"use strict";
(() => {
  const links = [...document.querySelectorAll("#toc a")];
  const sections = links.map((a) => document.getElementById(a.getAttribute("href").slice(1))).filter(Boolean);
  let queued = false;
  const update = () => {
    queued = false;
    let current = sections[0];
    for (const s of sections) if (s.getBoundingClientRect().top <= 140) current = s;
    if (window.innerHeight + window.scrollY >= document.documentElement.scrollHeight - 4) current = sections[sections.length - 1];
    links.forEach((a) => a.classList.toggle("on", a.getAttribute("href") === "#" + current.id));
  };
  window.addEventListener("scroll", () => { if (!queued) { queued = true; requestAnimationFrame(update); } }, { passive: true });
  update();
})();
