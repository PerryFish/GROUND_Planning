# Source Scope Audit

The SharedPtr is a class member in `include/explore/explore.h:122` and constructor assignment is in `src/explore.cpp:88`. No local `auto move_base_client_`, temporary client, reset call or callback-group lifetime defect exists. The action-name string is now also retained as a member.
