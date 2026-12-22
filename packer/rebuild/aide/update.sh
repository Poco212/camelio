#!/usr/bin/env bash
set -euo pipefail

base_work_dir="${1:-$PWD}"
aide_work_dir="${1:-$PWD/aide}"
aide_aur_repo="https://aur.archlinux.org/aide.git"
aide_pkg_file="${aide_work_dir}/PKGBUILD"
aide_src_tmpf="${aide_pkg_file}.src.tmp"
aide_pkg_newf="${aide_pkg_file}.new"

aide_cleanup() {

    rm -f "${aide_src_tmpf}" "${aide_pkg_newf}"
}

trap aide_cleanup EXIT

if [[ -d "${aide_work_dir}/.git" ]]; then
    git -C "${aide_work_dir}" pull --ff-only
else
    git clone "${aide_aur_repo}" "${aide_work_dir}"
fi

sed -i '/^#[[:space:]]*Contributor:/d' "${aide_pkg_file}"

if grep -qE '^# *Maintainer:' "${aide_pkg_file}"; then
    sed -i '0,/^# *Maintainer:.*/s|^# *Maintainer:.*|# Maintainer: Al Muhdil Karim <null@yuros.org>|' "${aide_pkg_file}"
else
    sed -i '1i# Maintainer: Al Muhdil Karim <null@yuros.org>' "${aide_pkg_file}"
fi


cat <<'EOF' > "${aide_src_tmpf}"
source=("https://github.com/aide/aide/releases/download/v$pkgver/aide-$pkgver.tar.gz"{,.asc} \
        "aide.conf"
        "aidecheck.service"
        "aidecheck.timer")
EOF

awk -v repl_file="${aide_src_tmpf}" '
    BEGIN {
        while ((getline line < repl_file) > 0) {
            repl = (repl == "" ? line : repl ORS line)
        }
        close(repl_file)
        in_src = 0
        done = 0
    }
    !done && /^[[:space:]]*source=\(/ {
        print repl
        done = 1
        if ($0 !~ /\)[[:space:]]*$/) {
            in_src = 1
        }
        next
    }
    in_src {
        if ($0 ~ /\)[[:space:]]*$/) {
            in_src = 0
    }
    next
  }
  { print }
' "${aide_pkg_file}" > "${aide_pkg_newf}"

test -s "${aide_pkg_newf}"

mv "${aide_pkg_newf}" "${aide_pkg_file}"
git -c core.pager=cat -C "${aide_work_dir}" diff -- PKGBUILD
cp -f "$aide_work_dir/"*  "$base_work_dir"
rm -f "$base_work_dir/PKGBUILD.src.tmp"
rm -fr "$aide_work_dir" 