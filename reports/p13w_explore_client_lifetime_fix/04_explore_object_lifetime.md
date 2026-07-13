# Explore Object Lifetime

`main` now explicitly stores `std::shared_ptr<Explore> explore_node`, spins that owner, then resets it after spin returns. A destructor marker precedes legitimate node teardown. Constructor exceptions are not caught and cannot leave a false-alive Explore executable.
