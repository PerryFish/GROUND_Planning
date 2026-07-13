from setuptools import find_packages, setup

package_name = "p2_synthetic_fast_livo_source"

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
    description="SYNTHETIC_SOURCE_ONLY_FOR_P2_ADAPTER_TEST for FAST-LIVO-like runtime validation.",
    license="Apache-2.0",
    entry_points={
        "console_scripts": [
            "synthetic_fast_livo_source_node = p2_synthetic_fast_livo_source.synthetic_fast_livo_source_node:main",
        ],
    },
)
