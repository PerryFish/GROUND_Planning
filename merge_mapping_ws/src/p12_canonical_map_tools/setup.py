from setuptools import setup

package_name = "p12_canonical_map_tools"

setup(
    name=package_name,
    version="0.0.1",
    packages=[package_name],
    data_files=[
        ("share/ament_index/resource_index/packages", [f"resource/{package_name}"]),
        (f"share/{package_name}", ["package.xml"]),
    ],
    install_requires=["setuptools"],
    zip_safe=True,
    maintainer="nuaa",
    maintainer_email="nuaa@example.com",
    description="Validation-only P12 time/QoS/map recovery tools.",
    license="Apache-2.0",
    entry_points={
        "console_scripts": [
            "p12_registered_cloud_accumulator = p12_canonical_map_tools.p12_registered_cloud_accumulator:main",
            "p12_ground_raytrace_projector = p12_canonical_map_tools.p12_ground_raytrace_projector:main",
            "p12_online_map_probe = p12_canonical_map_tools.p12_online_map_probe:main",
        ],
    },
)
