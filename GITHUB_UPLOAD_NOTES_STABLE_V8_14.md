# GitHub Upload Notes: Stable V8.14

This release is prepared as:

```bash
/home/nuaa/ZHY/Ground_Explore_v4/ground_explore_v4_stable_v8_14_manual_upload.tar.gz
```

Codex did not push this release in the current environment because no `origin` remote is configured and the parent Git metadata directory is read-only to the workspace sandbox. Use the manual upload package below.

If push fails or no remote exists, upload manually:

1. Create a new GitHub repository or use an existing repository.
2. Extract `ground_explore_v4_stable_v8_14_manual_upload.tar.gz`.
3. Check `.gitignore`.
4. Initialize and commit:

```bash
git init
git add .
git commit -m "STABLE V8.14: persistent interactive RViz, exploration watchdog, return home"
```

5. Add your remote and push:

```bash
git remote add origin <your_repo_url>
git push -u origin HEAD
git tag -a stable/v8.14-persistent-interactive-rviz-return-home -m "Stable V8.14: persistent interactive RViz, exploration watchdog, return home"
git push origin stable/v8.14-persistent-interactive-rviz-return-home
```

Do not include sensitive tokens in files or command history. Do not upload `build/`, `install/`, `log/`, `test-log/`, rosbag files, database logs, core dumps, or `*.tar.gz` debug packages.
