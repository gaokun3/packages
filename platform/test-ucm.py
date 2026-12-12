#!/usr/bin/env python3
"""Regression for UCM lookup, preserving distribution and administrator files."""
import importlib.machinery
import importlib.util
from pathlib import Path
import tempfile

source = Path(__file__).resolve().parent / "uki/ucm-alias"
loader = importlib.machinery.SourceFileLoader("gaokun3_ucm", str(source))
spec = importlib.util.spec_from_loader(loader.name, loader)
ucm = importlib.util.module_from_spec(spec)
loader.exec_module(ucm)
with tempfile.TemporaryDirectory() as directory:
    root = Path(directory)
    ucm.ROOT = root / "ucm2"
    ucm.STATE = root / "state"
    profile = ucm.ROOT / "Qualcomm/sc8280xp/HUAWEI-Gaokun3.conf"
    profile.parent.mkdir(parents=True)
    profile.write_text("Gaokun3 profile\n")
    shared = profile.with_name("sc8280xp.conf")
    shared.write_text("distribution dispatcher\n")
    target_dir = ucm.ROOT / "conf.d/sc8280xp"
    target_dir.mkdir(parents=True)
    existing = target_dir / "HUAWEI-existing.conf"
    existing.write_text("administrator configuration\n")
    assert not ucm.install_alias("OTHER", "sc8280xp", "unrelated")
    assert not ucm.install_alias(ucm.CARD_NAME, "sc8280xp", "../escape")
    assert not ucm.install_alias(ucm.CARD_NAME, "sc8280xp", "HUAWEI-existing")
    assert existing.read_text() == "administrator configuration\n"
    assert ucm.install_alias(ucm.CARD_NAME, "sc8280xp", "HUAWEI-GK_W7X-M1010-GK_W7X_PCB")
    target = target_dir / "HUAWEI-GK_W7X-M1010-GK_W7X_PCB.conf"
    assert target.is_symlink() and target.resolve() == profile
    assert not ucm.install_alias(ucm.CARD_NAME, "sc8280xp", target.stem)
    assert shared.read_text() == "distribution dispatcher\n"
    ucm.remove_aliases()
    assert not target.exists() and existing.exists()
    assert shared.read_text() == "distribution dispatcher\n"
print("PASS: per-card alias, identity checks, preserved existing files, tracked removal")
