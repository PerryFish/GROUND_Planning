import glob
import os

from setuptools import find_packages, setup

package_name = "merge_mapping_bringup"


def files(pattern):
    return [path for path in glob.glob(pattern) if os.path.isfile(path)]


setup(
    name=package_name,
    version="0.1.0",
    packages=find_packages(exclude=["test"]),
    data_files=[
        ("share/ament_index/resource_index/packages", [f"resource/{package_name}"]),
        (f"share/{package_name}", ["package.xml"]),
        (f"share/{package_name}/launch", files("launch/*.launch.py")),
        (f"share/{package_name}/config", files("config/*.yaml") + files("config/*.xml")),
        (f"share/{package_name}/rviz", files("rviz/*.rviz")),
        (f"share/{package_name}/scripts", files("scripts/*.sh")),
    ],
    install_requires=["setuptools"],
    zip_safe=True,
    maintainer="nuaa",
    maintainer_email="nuaa@example.com",
    description="Readonly bringup, configuration, and validation scripts for P1 ground mapping bridge.",
    license="Apache-2.0",
    entry_points={"console_scripts": []},
)
