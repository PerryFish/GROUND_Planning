from setuptools import find_packages, setup

package_name = "localization_status_monitor"

setup(
    name=package_name,
    version="0.1.0",
    packages=find_packages(exclude=["test"]),
    data_files=[
        ("share/ament_index/resource_index/packages", [f"resource/{package_name}"]),
        (f"share/{package_name}", ["package.xml"]),
    ],
    install_requires=["setuptools"],
    zip_safe=True,
    maintainer="nuaa",
    maintainer_email="nuaa@example.com",
    description="Localization health monitor and explore_lite resume gate.",
    license="Apache-2.0",
    entry_points={
        "console_scripts": [
            "localization_status_monitor_node = localization_status_monitor.localization_status_monitor_node:main",
        ],
    },
)
