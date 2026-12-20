"""Small, auditable PyPI installer for Exteragram-style plugin requirements.

Only universal pure-Python wheels (*-none-any.whl) are accepted. This is
intentionally not pip: native extensions, build backends, sdists, .pth startup
files and platform-specific wheels are rejected.
"""
from __future__ import annotations

import ast
import hashlib
import json
import os
import platform
import re
import shutil
import sys
import tempfile
import threading
import urllib.parse
import urllib.request
import zipfile
from email.parser import Parser
from pathlib import Path, PurePosixPath

_MAX_JSON = 8 * 1024 * 1024
_MAX_WHEEL = 24 * 1024 * 1024
_MAX_FILES = 6000
_LOCK = threading.RLock()
_NAME_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._-]{0,199}$")
_REQ_HEAD_RE = re.compile(r"^\s*([A-Za-z0-9][A-Za-z0-9._-]*)\s*(.*)$")
_SPEC_RE = re.compile(r"^(===|~=|==|!=|<=|>=|<|>)\s*([A-Za-z0-9.*+!_-]+)$")


class DependencyError(RuntimeError):
    pass


def _root() -> Path:
    configured = os.environ.get("S1LENTGRAM_PLUGIN_DATA_ROOT")
    base = Path(configured).expanduser() if configured else Path.home() / "Library" / "Application Support" / "S1lentGram" / "PluginData"
    return base.parent / "PythonPackages"


def _canonical(name: str) -> str:
    if not isinstance(name, str) or not _NAME_RE.fullmatch(name):
        raise DependencyError("Invalid package name")
    return re.sub(r"[-_.]+", "-", name).lower()


def _is_prerelease(value: str) -> bool:
    return bool(re.search(r"(?:[.-]?(?:a|b|rc|alpha|beta|pre|preview|dev)\d*)$", value, re.IGNORECASE))


def _version_key(value: str):
    # Small PEP 440 ordering subset: release, dev, alpha, beta, rc, final, post.
    text = str(value).lower().split("+", 1)[0]
    match = re.match(
        r"^(\d+(?:\.\d+)*)(?:(?:[-_.]?(a|alpha|b|beta|rc|pre|preview)(\d*)|[-_.]?dev(\d*)|[-_.]?post(\d*)))?$",
        text,
    )
    if not match:
        # Keep unknown version spellings deterministic, but below well-formed releases.
        return ((), -3, 0, text)
    release, pre_label, pre_number, dev_number, post_number = match.groups()
    release_key = tuple(int(part) for part in release.split("."))
    if dev_number is not None:
        phase, serial = -3, int(dev_number or 0)
    elif pre_label is not None:
        label = pre_label
        if label in ("a", "alpha"): phase = -2
        elif label in ("b", "beta"): phase = -1
        else: phase = 0
        serial = int(pre_number or 0)
    elif post_number is not None:
        phase, serial = 2, int(post_number or 0)
    else:
        phase, serial = 1, 0
    return (release_key, phase, serial, "")


def _satisfies(version: str, specifiers) -> bool:
    for operator, wanted in specifiers:
        if operator == "===":
            valid = version == wanted
        elif operator == "==":
            valid = version == wanted or (wanted.endswith(".*") and (version == wanted[:-2] or version.startswith(wanted[:-1])))
        elif operator == "!=":
            valid = not (version == wanted or (wanted.endswith(".*") and (version == wanted[:-2] or version.startswith(wanted[:-1]))))
        elif operator == ">=": valid = _version_key(version) >= _version_key(wanted)
        elif operator == "<=": valid = _version_key(version) <= _version_key(wanted)
        elif operator == ">": valid = _version_key(version) > _version_key(wanted)
        elif operator == "<": valid = _version_key(version) < _version_key(wanted)
        elif operator == "~=":
            prefix = wanted.split(".")
            compatible_prefix = ".".join(prefix[:-1]) if len(prefix) > 1 else prefix[0]
            valid = _version_key(version) >= _version_key(wanted) and (version == compatible_prefix or version.startswith(compatible_prefix + "."))
        else: valid = False
        if not valid:
            return False
    return True


def parse_requirement(value: str):
    if not isinstance(value, str) or " @ " in value or "[" in value or "]" in value:
        raise DependencyError("Extras and direct URLs are not supported yet: " + str(value))
    value = value.split(";", 1)[0].strip()
    match = _REQ_HEAD_RE.fullmatch(value)
    if not match:
        raise DependencyError("Unsupported PEP 508 requirement: " + str(value))
    name, specifier_text = match.groups()
    specifiers = []
    if specifier_text.strip():
        for raw in specifier_text.split(","):
            spec = _SPEC_RE.fullmatch(raw.strip())
            if not spec:
                raise DependencyError("Unsupported version constraint: " + str(value))
            specifiers.append((spec.group(1), spec.group(2)))
    return _canonical(name), tuple(specifiers)


def _marker_applies(requirement: str) -> bool:
    if ";" not in requirement:
        return True
    base, marker = requirement.split(";", 1)
    marker = marker.strip()
    match = re.fullmatch(
        r"(python_version|sys_platform|platform_system)\s*(==|!=|<=|>=|<|>)\s*['\"]([^'\"]+)['\"]",
        marker,
    )
    if "extra" in marker:
        return False
    if not match:
        raise DependencyError("Unsupported dependency environment marker: " + marker)
    key, operator, expected = match.groups()
    if key == "python_version":
        actual = ".".join(sys.version.split()[0].split(".")[:2])
        expected = ".".join(expected.split(".")[:2])
    elif key == "sys_platform":
        actual = sys.platform
    else:
        actual = platform.system()
    if operator == "==": return actual == expected
    if operator == "!=": return actual != expected
    if operator == ">=": return actual >= expected
    if operator == "<=": return actual <= expected
    if operator == ">": return actual > expected
    if operator == "<": return actual < expected
    return False


def _read_url(url: str, limit: int) -> bytes:
    request = urllib.request.Request(
        url,
        headers={"User-Agent": "S1lentGram-PythonPluginRuntime/1.0", "Accept": "application/json"},
    )
    with urllib.request.urlopen(request, timeout=30) as response:
        if response.geturl().split(":", 1)[0].lower() != "https":
            raise DependencyError("Package index redirected away from HTTPS")
        data = response.read(limit + 1)
    if len(data) > limit:
        raise DependencyError("PyPI response exceeds the size limit")
    return data


def _pypi_json(name: str):
    encoded = urllib.parse.quote(name, safe="")
    try:
        return json.loads(_read_url("https://pypi.org/pypi/" + encoded + "/json", _MAX_JSON))
    except DependencyError:
        raise
    except Exception as error:
        raise DependencyError("Unable to read PyPI metadata for " + name + ": " + str(error)) from error


def _wheel_for_release(release_files):
    candidates = []
    for item in release_files or ():
        filename = item.get("filename", "")
        if item.get("yanked", False) or not filename.endswith(".whl"):
            continue
        parts = filename[:-4].split("-")
        if len(parts) < 5:
            continue
        python_tag, abi_tag, platform_tag = parts[-3:]
        if abi_tag != "none" or platform_tag != "any":
            continue
        if not (python_tag in ("py3", "py2.py3") or python_tag.startswith("py3.")):
            continue
        digest = (item.get("digests") or {}).get("sha256")
        url = item.get("url")
        if not digest or not re.fullmatch(r"[0-9a-f]{64}", digest) or not isinstance(url, str) or not url.startswith("https://"):
            continue
        candidates.append(item)
    return sorted(candidates, key=lambda item: item["filename"])[0] if candidates else None


def _installed_state(root: Path):
    state_path = root / "state.json"
    try:
        value = json.loads(state_path.read_text(encoding="utf-8"))
        if isinstance(value, dict):
            return value
    except (OSError, ValueError, TypeError):
        pass
    return {"plugins": {}, "packages": {}}


def _save_state(root: Path, state):
    root.mkdir(parents=True, exist_ok=True)
    temporary = root / "state.json.tmp"
    temporary.write_text(json.dumps(state, sort_keys=True, indent=2), encoding="utf-8")
    os.replace(str(temporary), str(root / "state.json"))


def _metadata_from_wheel(data: bytes):
    with tempfile.TemporaryDirectory(prefix="s1lentgram-wheel-meta-") as directory:
        archive_path = Path(directory) / "package.whl"
        archive_path.write_bytes(data)
        with zipfile.ZipFile(archive_path) as archive:
            names = archive.namelist()
            metadata_names = [name for name in names if name.endswith(".dist-info/METADATA")]
            if len(metadata_names) != 1:
                raise DependencyError("Wheel must contain exactly one dist-info/METADATA")
            info = archive.getinfo(metadata_names[0])
            if info.file_size > 1024 * 1024:
                raise DependencyError("Wheel metadata is too large")
            return Parser().parsestr(archive.read(info).decode("utf-8", "replace"))


def _safe_extract_wheel(data: bytes, destination: Path):
    if len(data) > _MAX_WHEEL:
        raise DependencyError("Wheel exceeds the download size limit")
    destination.mkdir(parents=True, exist_ok=True)
    written = []
    with tempfile.TemporaryDirectory(prefix="s1lentgram-wheel-") as directory:
        archive_path = Path(directory) / "package.whl"
        archive_path.write_bytes(data)
        with zipfile.ZipFile(archive_path) as archive:
            members = archive.infolist()
            if len(members) > _MAX_FILES:
                raise DependencyError("Wheel contains too many files")
            if sum(member.file_size for member in members) > 64 * 1024 * 1024:
                raise DependencyError("Wheel expands beyond the uncompressed size limit")
            seen_names = set()
            for member in members:
                raw = member.filename
                if raw in seen_names:
                    raise DependencyError("Wheel contains duplicate file paths")
                seen_names.add(raw)
                path = PurePosixPath(raw)
                if path.is_absolute() or ".." in path.parts or "\\" in raw:
                    raise DependencyError("Unsafe path inside wheel")
                if not raw or raw.endswith("/"):
                    continue
                if raw.endswith(".pth") or "/scripts/" in raw or raw.startswith("scripts/"):
                    raise DependencyError("Wheel contains executable startup or script files")
                mode = (member.external_attr >> 16) & 0o170000
                if mode == 0o120000:
                    raise DependencyError("Symlinks are not allowed in wheels")
                if member.file_size > _MAX_WHEEL:
                    raise DependencyError("Wheel member exceeds size limit")
            for member in members:
                raw = member.filename
                if raw.endswith("/") or raw.endswith(".pth"):
                    continue
                path = PurePosixPath(raw)
                parts = list(path.parts)
                if len(parts) >= 3 and parts[0].endswith(".data") and parts[1] in ("purelib", "platlib"):
                    parts = parts[2:]
                elif len(parts) >= 2 and parts[0].endswith(".data"):
                    continue
                if not parts:
                    continue
                target = destination.joinpath(*parts)
                target.parent.mkdir(parents=True, exist_ok=True)
                with archive.open(member) as source, target.open("wb") as output:
                    shutil.copyfileobj(source, output)
                written.append("/".join(parts))
    return sorted(set(written))


def _resolve_and_install(name: str, specifiers, root: Path, state, resolving: set[str], installed_for_plugin: set[str]):
    if name in resolving:
        return
    resolving.add(name)
    try:
        package_record = state["packages"].get(name)
        if package_record:
            active_version = package_record.get("version", "")
            if _satisfies(active_version, specifiers):
                installed_for_plugin.add(name)
                for dependency in package_record.get("requires", []):
                    dep_name, dep_specifiers = parse_requirement(dependency)
                    _resolve_and_install(dep_name, dep_specifiers, root, state, resolving, installed_for_plugin)
                return
            raise DependencyError(
                "Version conflict for " + name + ": installed " + active_version +
                " does not satisfy " + (",".join(op + ver for op, ver in specifiers) or "any")
            )

        metadata = _pypi_json(name)
        releases = metadata.get("releases", {})
        matching = [
            version for version, files in releases.items()
            if _wheel_for_release(files) and _satisfies(version, specifiers)
        ]
        stable = [version for version in matching if not _is_prerelease(version)]
        choices = sorted(stable or matching, key=_version_key, reverse=True)
        if not choices:
            raise DependencyError("No compatible pure-Python wheel for " + name + " " + ",".join(op + ver for op, ver in specifiers))
        version = choices[0]
        wheel = _wheel_for_release(releases[version])
        wheel_data = _read_url(wheel["url"], _MAX_WHEEL)
        if hashlib.sha256(wheel_data).hexdigest() != wheel["digests"]["sha256"]:
            raise DependencyError("SHA-256 verification failed for " + name)

        package_metadata = _metadata_from_wheel(wheel_data)
        metadata_name = _canonical(package_metadata.get("Name", ""))
        metadata_version = package_metadata.get("Version", "")
        if metadata_name != name or metadata_version != version:
            raise DependencyError("Wheel metadata does not match the PyPI release")
        python_requirement = package_metadata.get("Requires-Python")
        if python_requirement:
            python_specifiers = []
            for raw in python_requirement.split(","):
                spec = _SPEC_RE.fullmatch(raw.strip())
                if not spec:
                    raise DependencyError("Unsupported Requires-Python constraint: " + python_requirement)
                python_specifiers.append((spec.group(1), spec.group(2)))
            if not _satisfies(".".join(sys.version.split()[0].split(".")[:3]), python_specifiers):
                raise DependencyError("Package requires Python " + python_requirement)
        requires = list(package_metadata.get_all("Requires-Dist", []))
        # Marked dependencies are evaluated against this iOS Python runtime.
        unconditional = []
        for dependency in requires:
            if _marker_applies(dependency):
                unconditional.append(dependency.split(";", 1)[0].strip())

        staging = root / (".staging-" + name)
        if staging.exists():
            shutil.rmtree(staging)
        installed_files = _safe_extract_wheel(wheel_data, staging)
        packages_dir = root / "site-packages"
        packages_dir.mkdir(parents=True, exist_ok=True)
        # Validate all collisions before mutating the shared import directory.
        for file_name in installed_files:
            relative = PurePosixPath(file_name)
            staged_file = staging.joinpath(*relative.parts)
            target = packages_dir.joinpath(*relative.parts)
            if target.exists():
                if not target.is_file() or hashlib.sha256(target.read_bytes()).digest() != hashlib.sha256(staged_file.read_bytes()).digest():
                    raise DependencyError("Package file conflict: " + file_name)
        for file_name in installed_files:
            relative = PurePosixPath(file_name)
            staged_file = staging.joinpath(*relative.parts)
            target = packages_dir.joinpath(*relative.parts)
            target.parent.mkdir(parents=True, exist_ok=True)
            if target.exists():
                staged_file.unlink()
            else:
                shutil.move(str(staged_file), str(target))
        shutil.rmtree(staging, ignore_errors=True)

        state["packages"][name] = {
            "version": version,
            "requires": unconditional,
            "wheel": wheel["filename"],
            "files": installed_files,
        }
        installed_for_plugin.add(name)
        _save_state(root, state)
        for dependency in unconditional:
            dep_name, dep_specifiers = parse_requirement(dependency)
            _resolve_and_install(dep_name, dep_specifiers, root, state, resolving, installed_for_plugin)
    finally:
        resolving.discard(name)


def _cleanup_unreferenced_packages(root: Path, state):
    referenced = {name for values in state.get("plugins", {}).values() for name in values}
    packages_dir = root / "site-packages"
    retained_files = {
        file_name
        for package_name, package_record in state.get("packages", {}).items()
        if package_name in referenced
        for file_name in package_record.get("files", [])
    }
    for name, record in list(state.get("packages", {}).items()):
        if name in referenced:
            continue
        for file_name in record.get("files", []):
            if file_name in retained_files:
                continue
            target = packages_dir.joinpath(*PurePosixPath(file_name).parts)
            try:
                if target.is_file() or target.is_symlink():
                    target.unlink()
            except OSError:
                pass
        state["packages"].pop(name, None)
    if packages_dir.exists():
        for directory in sorted((p for p in packages_dir.rglob("*") if p.is_dir()), key=lambda p: len(p.parts), reverse=True):
            try:
                directory.rmdir()
            except OSError:
                pass
    _save_state(root, state)


def install_plugin_requirements(plugin_id: str, source: str):
    """AST-read __requirements__, install pure wheels and add their import path."""
    if not isinstance(plugin_id, str) or not re.fullmatch(r"[A-Za-z0-9._-]{1,80}", plugin_id):
        raise DependencyError("Invalid plugin identifier")
    try:
        tree = ast.parse(source, filename=plugin_id + ".plugin")
    except SyntaxError as error:
        raise DependencyError("Plugin source has invalid Python syntax: " + str(error)) from error
    requirements = []
    for node in tree.body:
        if isinstance(node, ast.Assign) and any(isinstance(target, ast.Name) and target.id == "__requirements__" for target in node.targets):
            try:
                value = ast.literal_eval(node.value)
            except Exception as error:
                raise DependencyError("__requirements__ must be a literal list of strings") from error
            if not isinstance(value, (list, tuple)) or not all(isinstance(item, str) for item in value):
                raise DependencyError("__requirements__ must be a list of strings")
            requirements.extend(value)
            break
    root = _root()
    packages_dir = root / "site-packages"
    with _LOCK:
        state = _installed_state(root)
        state.setdefault("plugins", {})
        state.setdefault("packages", {})
        resolved = set()
        try:
            for requirement in requirements:
                if not _marker_applies(requirement):
                    continue
                name, specifiers = parse_requirement(requirement)
                _resolve_and_install(name, specifiers, root, state, set(), resolved)
            state["plugins"][plugin_id] = sorted(resolved)
            _cleanup_unreferenced_packages(root, state)
        except Exception:
            # Keep a previous successful dependency set intact and discard only
            # newly installed packages that no installed plugin references.
            _cleanup_unreferenced_packages(root, state)
            raise
        if str(packages_dir) not in sys.path:
            sys.path.insert(0, str(packages_dir))
    return tuple(sorted(resolved))


def release_plugin_requirements(plugin_id: str):
    """Drop this plugin's references; remove packages no other plugin needs."""
    root = _root()
    with _LOCK:
        state = _installed_state(root)
        state.setdefault("plugins", {}).pop(plugin_id, None)
        _cleanup_unreferenced_packages(root, state)
