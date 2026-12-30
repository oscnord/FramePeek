const video = document.querySelector("video");
if (!matchMedia("(prefers-reduced-motion: reduce)").matches)
  video.play().catch(() => {});

// The eyes are a hole in the page and replace the cursor there
const hole = document.querySelector(".hole");
hole.addEventListener("pointermove", ({ clientX, clientY }) => {
  const box = hole.getBoundingClientRect();
  hole.style.setProperty("--x", `${clientX - box.x}px`);
  hole.style.setProperty("--y", `${clientY - box.y}px`);
});
