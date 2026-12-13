# CMake can pad its build-tree RUNPATH with an empty search entry.
file(RPATH_CHANGE FILE "/bundle/Hyprland" OLD_RPATH "/opt/cpu/lib:" NEW_RPATH "/opt/cpu/lib")
