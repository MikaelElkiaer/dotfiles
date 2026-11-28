cmd() {
  # List tags sorted by semantic version
  crane ls "$(arg:image)" | sed -n 's,^\([vV]\?[0-9]\+\.[0-9]\+\.[0-9]\+\)$,\1,p' | sort -V | tail
}
