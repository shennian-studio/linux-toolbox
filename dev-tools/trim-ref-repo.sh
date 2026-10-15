#!/usr/bin/env bash
set -euo pipefail

# ============================================================
#  trim-ref-repo.sh
#  把参考项目裁剪成"Agent 参考知识库"，删掉噪音文件让 LLM
#  读起来更省 token。
#
#  ⚠️  ⚠️  ⚠️  强烈警告  ⚠️  ⚠️  ⚠️
#
#  这是一个【不可逆的批量删除】脚本。它会：
#    1. 直接 rm -rf 目标目录下的大量文件和目录，
#       不进回收站、不备份、不让你反悔。
#    2. 删掉 .git 目录 —— 删了就再也不是 git 仓库，
#       无法 git restore / git checkout 找回任何东西。
#    3. 误删后没有任何撤销途径。
#
#  使用前必须确认：
#    ✔ 目标目录是你【专门放参考/裁剪副本】的位置
#      （比如 /mnt/shared/ref-project/xxx），
#       而不是你正在开发、或唯一存有数据的项目主目录！
#    ✔ 该目录里没有你自己写的、还未备份的重要文件。
#    ✔ 脚本没有"只读/误删防护"，路径写错就是真删。
#
#  强烈建议：
#    1. 先用 --dry-run 跑一遍，逐行核对要删的东西对不对
#       —— 这是唯一的安全预览，务必养成习惯。
#    2. 如果拿不准，先把目录整个 cp -r 备份一份再操作。
#    3. 对生产/主力开发目录禁用此脚本。
#
#  保留：源代码、文档(.md)、配置、构建脚本
#  删除：.git、测试代码、媒体资源、构建产物、lock 文件、
#        平台壳构建脚本、CI 配置
#
#  用法:
#    trim-ref-repo.sh <项目目录> [--dry-run] [--keep-tests] [--keep-media]
#
#  示例:
#    # 1) 先预览要删什么（强烈建议每次先做这步）
#    ./trim-ref-repo.sh /mnt/shared/ref-project/foo --dry-run
#    # 2) 确认无误后真正执行
#    ./trim-ref-repo.sh /mnt/shared/ref-project/foo
# ============================================================

if [[ $# -lt 1 ]]; then
  cat <<'USAGE'
用法: trim-ref-repo.sh <项目目录> [--dry-run] [--keep-tests] [--keep-media]

  把参考项目裁剪成干净的 Agent 参考知识库（删噪音，留代码+文档）。

  ⚠️  不可逆删除，会删 .git，无撤销途径。
  ⚠️  只对你专门放参考/副本的目录用，别用在主力开发目录！

  选项:
    --dry-run      只打印预览要删什么，不实际删除（强烈建议先跑这个）
    --keep-tests   保留测试代码
    --keep-media   保留图片/字体等媒体文件
    --yes, -y      跳过交互式确认（非交互/自动化场景用，务必先确认目标目录）

  示例:
    ./trim-ref-repo.sh /mnt/shared/ref-project/foo --dry-run   # 预览
    ./trim-ref-repo.sh /mnt/shared/ref-project/foo            # 交互确认后执行
    ./trim-ref-repo.sh /mnt/shared/ref-project/foo --yes      # 跳过确认直接执行
USAGE
  exit 1
fi

TARGET="$1"
shift || true
DRY_RUN=false
KEEP_TESTS=false
KEEP_MEDIA=false
ASSUME_YES=false
for a in "$@"; do
  case "$a" in
    --dry-run) DRY_RUN=true ;;
    --keep-tests) KEEP_TESTS=true ;;
    --keep-media) KEEP_MEDIA=true ;;
    --yes|-y) ASSUME_YES=true ;;
    *) echo "未知选项: $a"; exit 1 ;;
  esac
done

if [[ ! -d "$TARGET" ]]; then
  echo "错误: 目录不存在: $TARGET"
  exit 1
fi

# ---- 执行前强制确认（非 dry-run 模式）----
if ! $DRY_RUN; then
  echo "!"
  echo "!  ⚠️  即将对以下目录执行【不可逆】删除："
  echo "!  $TARGET"
  echo "!  会删除: 测试代码 / 媒体资源 / 构建产物 / lock 文件 / .git"
  echo "!  删除后无法撤销（.git 没了就没有 git restore 了）。"
  echo "!"
  if $ASSUME_YES; then
    echo "  (--yes 已指定，跳过确认直接执行)"
  elif [[ -t 0 ]]; then
    read -r -p "确认继续? 输入 'yes' 继续，其他任意输入取消: " ans
    if [[ "$ans" != "yes" ]]; then
      echo "已取消。建议先用 --dry-run 预览，或先备份该目录。"
      exit 1
    fi
  else
    echo "非交互模式且未指定 --yes，拒绝执行。请手动确认后加 --yes。"
    exit 1
  fi
fi

FILES_BEFORE=$(find "$TARGET" -type f | wc -l)
SIZE_BEFORE_KB=$(du -sk "$TARGET" | cut -f1)
echo "目标: $TARGET"
echo "清理前: $(du -sh "$TARGET" | cut -f1) / $FILES_BEFORE 个文件"
echo "---"

rm_target() { # rm_target <file-or-dir>
  local p="$1"
  if $DRY_RUN; then
    echo "  [dry-run] 将删除: ${p#$TARGET/}"
  else
    rm -rf "$p"
  fi
}

# ---- 0. 版本控制 ----
echo "[0/6] 删除 .git ..."
[[ -d "$TARGET/.git" ]] && rm_target "$TARGET/.git"
[[ -f "$TARGET/.git" ]] && rm_target "$TARGET/.git"   # submodule/gitdir 文件

# ---- 1. 测试代码 ----
if $KEEP_TESTS; then
  echo "[1/6] 跳过测试代码 (--keep-tests)"
else
  echo "[1/6] 删除测试代码 ..."
  for d in test tests test-js test-py __tests__ e2e; do
    [[ -d "$TARGET/$d" ]] && rm_target "$TARGET/$d"
  done
  # 平台子目录里的测试（Flutter: ios/RunnerTests, android/app/src/test 等）
  while IFS= read -r -d '' d; do
    [[ "$d" == "$TARGET" ]] && continue
    rm_target "$d"
  done < <(find "$TARGET" -maxdepth 4 -type d \( -name "RunnerTests" -o -name "tests" -o -name "test" \
    \) -not -path "*/node_modules/*" -print0)
  # 散落在源码目录里的测试文件（递归匹配，不限目录名）
  local_test_count=0
  while IFS= read -r -d '' f; do
    local_test_count=$((local_test_count + 1))
    rm_target "$f"
  done < <(find "$TARGET" -type f \( \
    -name "*.test.ts" -o -name "*.test.js" -o -name "*.spec.ts" -o -name "*.spec.js" \
    -o -name "*_test.go" -o -name "*_test.py" -o -name "test_*.py" \
    -o -name "*.test.dart" -o -name "*_test.dart" \
  \) -print0)
  echo "  顶层测试目录 + $local_test_count 个散落测试文件"
fi

# ---- 2. 媒体资源 ----
if $KEEP_MEDIA; then
  echo "[2/6] 跳过媒体文件 (--keep-media)"
else
  echo "[2/6] 删除媒体/资源 ..."
  # 整个资源目录（几乎全是图片媒体）
  for d in assets pics pic images img media resources; do
    [[ -d "$TARGET/$d" ]] && rm_target "$TARGET/$d"
    # 嵌套在文档站里的图片目录
  done
  while IFS= read -r -d '' d; do
    [[ "$d" == "$TARGET" ]] && continue
    rm_target "$d"
  done < <(find "$TARGET" -type d \( -name "assets" -o -name "pics" -o -name "images" -o -name "img" \
    \) -not -path "*/node_modules/*" -print0)
  # 散落的媒体文件
  while IFS= read -r -d '' f; do
    rm_target "$f"
  done < <(find "$TARGET" -type f \( \
    -iname "*.png" -o -iname "*.jpg" -o -iname "*.jpeg" -o -iname "*.gif" \
    -o -iname "*.webp" -o -iname "*.bmp" -o -iname "*.ico" -o -iname "*.icns" \
    -o -iname "*.svg" -o -iname "*.ttf" -o -iname "*.otf" -o -iname "*.woff" \
    -o -iname "*.woff2" -o -iname "*.mp3" -o -iname "*.wav" -o -iname "*.mp4" \
    -o -iname "*.mov" -o -iname "*.mov" -o -iname "*.pdf" \
  \) -not -path "*/.git/*" -print0)
fi

# ---- 3. 二进制与编译产物 ----
echo "[3/6] 删除二进制 ..."
while IFS= read -r -d '' f; do
  rm_target "$f"
done < <(find "$TARGET" -type f \( \
  -iname "*.exe" -o -iname "*.dll" -o -iname "*.so" -o -iname "*.dylib" \
  -o -iname "*.bin" -o -iname "*.o" -o -iname "*.a" -o -iname "*.pyc" \
  -o -iname "*.pyo" -o -iname "*.class" -o -iname "*.jar" -o -iname "*.whl" \
  -o -iname "*.egg" -o -iname "*.app" -o -iname "*.zip" -o -iname "*.tar.gz" \
  -o -iname "*.tgz" -o -iname "*.wasm" \
\) -print0)

# ---- 4. 构建产物目录 ----
echo "[4/6] 删除构建产物目录 ..."
while IFS= read -r -d '' d; do
  [[ "$d" == "$TARGET" ]] && continue
  rm_target "$d"
done < <(find "$TARGET" -type d \( \
  -name "node_modules" -o -name "dist" -o -name ".next" -o -name "out" \
  -o -name "build" -o -name ".build" -o -name ".dart_tool" -o -name "target" \
  -o -name "__pycache__" -o -name ".mypy_cache" -o -name "venv" -o -name ".venv" \
  -o -name "Pods" -o -name ".gradle" \
\) -not -path "*/node_modules/*" -print0)

# ---- 5. lock 文件（纯噪音，删）----
echo "[5/6] 删除 lock 文件 ..."
while IFS= read -r -d '' f; do
  rm_target "$f"
done < <(find "$TARGET" -type f \( \
  -name "package-lock.json" -o -name "npm-shrinkwrap.json" -o -name "yarn.lock" \
  -o -name "pnpm-lock.yaml" -o -name "Cargo.lock" -o -name "go.sum" \
  -o -name "Gemfile.lock" -o -name "poetry.lock" -o -name "uv.lock" \
  -o -name "Pipfile.lock" -o -name "pubspec.lock" -o -name "composer.lock" \
\) -print0)

# ---- 6. 平台壳目录（保留 .dart/.swift 源码，删构建脚本）----
echo "[6/6] 精简平台壳目录 ..."
for plat in android ios macos; do
  if [[ -d "$TARGET/$plat" ]]; then
    # gradle 构建脚本、xcodeproj、xcworkspace 对理解逻辑没用
    while IFS= read -r -d '' f; do
      rm_target "$f"
    done < <(find "$TARGET/$plat" \( \
      -name "*.gradle" -o -name "*.gradle.kts" -o -name "gradle.properties" \
      -o -name "gradlew" -o -name "gradlew.bat" -o -name "*.xcodeproj" \
      -o -name "*.xcworkspace" -o -name "Podfile" -o -name "Podfile.lock" \
      -o -name "Podfile.lock" -o -name "*.pbxproj" \
    \) -print0)
    # xcodeproj 是目录
    while IFS= read -r -d '' d; do
      rm_target "$d"
    done < <(find "$TARGET/$plat" -maxdepth 3 -type d \( -name "*.xcodeproj" -o -name "*.xcworkspace" -o -name "build" \) -print0)
    echo "  已精简 $plat/（保留平台相关源码）"
  fi
done
# CI 配置
[[ -d "$TARGET/.github" ]] && {
  while IFS= read -r -d '' f; do
    rm_target "$f"
  done < <(find "$TARGET/.github" -type f \( -path "*/workflows/*" -o -name "*.yml" -o -name "*.yaml" \) -print0)
  echo "  已删除 .github 的 CI/配置"
}

# ---- 统计 ----
echo "---"
FILES_AFTER=$(find "$TARGET" -type f | wc -l)
SIZE_AFTER_KB=$(du -sk "$TARGET" | cut -f1)
if $DRY_RUN; then
  echo "(dry-run 模式，未实际删除)"
  exit 0
fi
echo "清理前: $(numfmt --to=si $((SIZE_BEFORE_KB * 1024))) / $FILES_BEFORE 个文件"
echo "清理后: $(numfmt --to=si $((SIZE_AFTER_KB * 1024))) / $FILES_AFTER 个文件"
DEL=$((FILES_BEFORE - FILES_AFTER))
((DEL < 0)) && DEL=0
SAVED_KB=$((SIZE_BEFORE_KB - SIZE_AFTER_KB)); ((SAVED_KB < 0)) && SAVED_KB=0
echo "删除:   $DEL 个文件, $(numfmt --to=si $((SAVED_KB * 1024)))"
echo "完成！"
