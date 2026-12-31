"""Demo app that fails on purpose in one of three ways."""

import sys


def missing_package():
    """Fail because a Python package was never installed."""
    import a_package_we_forgot_to_install  # noqa: F401


def failing_test():
    """Fail because the calculated total is wrong."""
    total = sum([100, 200])
    assert total == 350, f"Expected order total 350 but got {total}"


def missing_file():
    """Fail because a config file does not exist."""
    open("config/production.yaml")


if __name__ == "__main__":
    problems = {
        "missing-package": missing_package,
        "failing-test": failing_test,
        "missing-file": missing_file,
    }
    print("Starting demo app build...")
    problems[sys.argv[1]]()
