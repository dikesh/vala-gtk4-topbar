using Topbar;

int main(string[] args) {
  // Avoid Mesa ANV Vulkan dmabuf stride/height protocol errors on fractional-scaled surfaces.
  Environment.set_variable ("GSK_RENDERER", "gl", false);
  return new App().run(args);
}
