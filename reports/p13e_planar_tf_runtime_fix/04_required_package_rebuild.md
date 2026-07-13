# Required package rebuild

Package rebuild: `NOT_REQUIRED`.

The clean-smoke command invokes a direct Python source path rather than a colcon executable or installed Python copy. Rebuilding `ground_mapping_bridge` or any other workspace package would not update this runtime file and would be unrelated work. Python compilation of the actual runtime file passed.

