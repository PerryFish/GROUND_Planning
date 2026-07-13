from setuptools import find_packages, setup

package_name = "bimodal_map_adapter"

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
    description="Adapter from FAST-LIVO native mapping outputs to bimodal 3D map interfaces.",
    license="Apache-2.0",
    entry_points={
        "console_scripts": [
            "map3d_adapter_node = bimodal_map_adapter.map3d_adapter_node:main",
        ],
    },
)
