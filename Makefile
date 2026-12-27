DERIVED_DATA := build/DerivedData
# ビルドしたアプリ（ビルドのフォルダの中。開発のビルドとして起動・登録するのは、下の DEV_APP に写したもの）
APP := $(DERIVED_DATA)/Build/Products/Debug/Pinstage.app
RELEASE_APP := $(DERIVED_DATA)/Build/Products/Release/Pinstage.app
INSTALL_BUILT_APP := $(DERIVED_DATA)/Build/Products/Install/Pinstage.app
# 開発のビルド（make build・run・install）の ID。make stop が、配る版を止めないよう、この ID のアプリだけを終了する。
# ID と画面の名前は project.yml の Debug・Install で決めている（変えるときは、ここも合わせる。決まりは共通のノート「Pinシリーズの決まり」の 3 の節）
DEV_BUNDLE_ID := app.nexy.Pinstage.dev
# Pinstage Dev が動いているか（シェルの条件に使う。動いていれば成功）
DEV_RUNNING = lsappinfo find bundleid=$(DEV_BUNDLE_ID) 2>/dev/null | grep -q .
# 開発のビルドを置く場所（make run・make install のどちらも、ビルドしたものをここの「Pinstage Dev.app」に写して置き換える）。
# 開発版のアプリをいつも 1 つにし、許可の一覧（ファイルの名前が出る）や Spotlight で、配る版の Pinstage.app と見分けられるようにする。
# 同じ ID のアプリが 2 か所にあると、どちらが開くか・どちらに許可を与えたかが分かりにくいので、Launch Services にはここだけを登録する。
# ファイルの名前を決める PRODUCT_NAME は変えない（Pinstage.app を前提にした手順が動かなくなるため。決まりは共通のノート「Pinシリーズの決まり」の 3 の節）
INSTALL_DIR ?= /Applications
DEV_APP := $(INSTALL_DIR)/Pinstage Dev.app
# アプリの版（project.yml の CFBundleShortVersionString）。1.0.0 より前は β版
VERSION := $(shell sed -n 's/.*CFBundleShortVersionString: *"\(.*\)"/\1/p' project.yml)
# β版として出すときは BETA=1 のように番号を渡す（タグは v0.1.0-beta.1、GitHub ではプレリリースにする）
BETA ?=
RELEASE_NAME := $(VERSION)$(if $(BETA),-beta.$(BETA))
DIST_BASE := dist/Pinstage-$(RELEASE_NAME)
DIST_ZIP := $(DIST_BASE).zip
DIST_DMG := $(DIST_BASE).dmg

# 署名（決まりは、共通のノート「Pinシリーズの決まり」の 4・5 の節と docs/ARCHITECTURE.md の「署名」。Pinshelf と同じ作り）。
# 開発のビルド・更新の試験・補助の道具は、開発用の証明書で署名する（make cert で一度だけ作る）。
# 証明書がなければ止めて案内を出す（黙ってアドホック署名にしない）。ADHOC=1 を付けたときだけ、注意を出してアドホック署名にする。
# 作者以外がソースからビルドするときは、DEV_CERT="〇〇 Dev Signing" のように自分の証明書の名前を渡せる
DEV_CERT ?= nexy Dev Signing
ADHOC ?=
# BETA=1 とそろえて、1 だけを受け付ける（true・yes などは、気づかずに証明書のビルドになるので止める）
ifneq ($(filter-out 1,$(ADHOC)),)
$(error ADHOC には 1 だけを渡せます（いまの値: $(ADHOC)）。アドホック署名にするときは ADHOC=1、しないときは付けない)
endif
DEV_SIGN := $(if $(filter 1,$(ADHOC)),-,$(DEV_CERT))
# 開発用の証明書で署名するときに、xcodebuild に渡す引数。
# 外の部品の中にも署名するもの（FeedbackKit の翻訳表の入れ物 FeedbackKit_FeedbackKit.bundle）があり、部品の設定は「自動で署名」のため、
# 証明書だけを渡すと開発チームを求めて止まる。手動の署名も一緒に渡し、アプリと同じ証明書で署名させる（Pinstage のターゲットはもともと手動）。
# 更新の試験（update-test.sh）にも、引数で CODE_SIGN_STYLE=Manual を渡す
DEV_SIGN_FLAGS = CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY="$(DEV_SIGN)"
# ビルドしたアプリが、想定の署名（開発用の証明書。ADHOC=1 のときはアドホック署名）になったかを確かめる。
# 開発用の証明書は人ごとに違い、指紋を決めておけないので、名前で見る（配る版は signing-check.sh で指紋を見る）
DEV_SIGN_WANT := $(if $(filter 1,$(ADHOC)),Signature=adhoc,Authority=$(DEV_CERT))
check_dev_signed = codesign -dvv "$(1)" 2>&1 | grep -qxF "$(DEV_SIGN_WANT)" || { \
	echo "$(1) が、想定の署名（$(DEV_SIGN_WANT)）になっていません。いまの署名:" >&2; \
	codesign -dvv "$(1)" 2>&1 | grep -E '^(Authority|Signature)=' >&2; exit 1; }
# 配る版（make dist・make publish）は、作者の金庫の中の「nexy Release Signing」で署名する。証明書は project.yml の
# Release の CODE_SIGN_IDENTITY（SHA-1）で決めていて、ここではビルドの前後の確かめのために読む。ADHOC=1 は効かない。
# 金庫は scripts/vault.sh が開けて、必ず閉める
RELEASE_SIGN_IDENTITY = $(or $(shell sed -n 's/^ *CODE_SIGN_IDENTITY: *\([0-9A-F]\{40\}\) *$$/\1/p' project.yml),\
	$(error project.yml の Release に、CODE_SIGN_IDENTITY（証明書の SHA-1）がありません))
# 金庫の中の、更新ファイルに署名する鍵のアカウント名（Sparkle の道具に渡す）
SPARKLE_ACCOUNT := nexy-release
# Launch Services（アプリの場所とアイコンを覚えている macOS の仕組み）に、アプリを登録し直す道具。
# make run・make install はアプリを DEV_APP にファイルごとに写すので、写している途中（署名のファイルがまだない）のアプリを macOS が先に見つけて、
# 「開けないアプリ」（アイコンに 🚫 の印）と覚えることがある。写し終えてから登録し直して、正しい状態に替える。
# アイコンを変えたあとも、Finder・Dock が前のアイコン（アイコンを入れる前の仮のもの）を出し続けないようにする役目もある
LSREGISTER := /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
# $(call register_app,アプリの場所): アプリを Launch Services に登録し直す（失敗しても止めない）
register_app = touch "$(1)"; $(LSREGISTER) -f "$(1)" >/dev/null 2>&1 || true
# $(call unregister_app,アプリの場所): アプリの Launch Services の登録を外す（登録されていなくても止めない）
unregister_app = $(LSREGISTER) -u "$(1)" >/dev/null 2>&1 || true
# $(call place_dev_app,ビルドしたアプリ): DEV_APP に写して置き換え、Launch Services には DEV_APP だけを登録する（ビルドのフォルダのものは外す）
place_dev_app = mkdir -p "$(DEV_APP)" && rsync -a --delete "$(1)/" "$(DEV_APP)/" && \
	{ $(call unregister_app,$(APP)); $(call unregister_app,$(INSTALL_BUILT_APP)); $(call register_app,$(DEV_APP)); }
# xcodebuild に足す引数（ふだんは空）
XCODEBUILD_FLAGS ?=

XCODEBUILD := xcodebuild -project Pinstage.xcodeproj -scheme Pinstage -sdk macosx \
	-derivedDataPath $(DERIVED_DATA) $(XCODEBUILD_FLAGS)

# 更新の仕組み（Sparkle）。公式の配布物を取り寄せて Vendor/Sparkle に置く（リポジトリには入れない。Pinshelf と同じ版）。
# 版を上げるときは、SPARKLE_VERSION と SPARKLE_SHA256（配布物 Sparkle-版.tar.xz の SHA-256）を一緒に変える
SPARKLE_VERSION := 2.10.1
SPARKLE_SHA256 := 1a856d2a9edb8e628de88121d7be04cf0e2167f8641650b78fca00b14244cf27
SPARKLE_DIR := Vendor/Sparkle
# 取り寄せた版の印（版を上げると名前が変わり、取り寄せ直す）
SPARKLE_STAMP := $(SPARKLE_DIR)/.version-$(SPARKLE_VERSION)
# 更新ファイルの署名を確かめる公開鍵（project.yml の PINSTAGE_UPDATE_PUBLIC_KEY）
# （最初の 1 行だけ読む。Debug・Install の空の値は読まない。make publish でだけ使うので、使うときに読む）
UPDATE_PUBLIC_KEY = $(shell sed -n '/^ *PINSTAGE_UPDATE_PUBLIC_KEY: *"\(.*\)"/{s//\1/p;q;}' project.yml)
# Release を作るリポジトリ（手元には写しの yzanbo などほかの送り先もあるので、gh にはいつもこれを渡す）
GITHUB_REPO := nexy-apps/pinstage
# 配る更新ファイル（zip）を置く場所。版の一覧（appcast.xml）の中のダウンロード元になる
RELEASE_DOWNLOAD_URL := https://github.com/$(GITHUB_REPO)/releases/download/v$(RELEASE_NAME)/
# 版の一覧（appcast.xml）を置く場所。組織 nexy-apps の GitHub Pages（https://nexy-apps.github.io/pinstage/appcast.xml）。
# アプリのリポジトリには置かない（make publish が、置き場所のリポジトリに書き込んで送る）
APPCAST_REPO := https://github.com/nexy-apps/nexy-apps.github.io.git
APPCAST_SITE := build/appcast-site
APPCAST_FILE := pinstage/appcast.xml
# 更新の試験で、新しい版を配る手元のサーバーのポート（Pin シリーズの試験どうしでぶつからないよう、Pinshelf は 8765、Pinshot は 8766）。
# ほかで使っているときは make update-test UPDATE_TEST_PORT=8800 のように替える
UPDATE_TEST_PORT ?= 8767

.PHONY: generate build release dist dist-in-vault publish publish-in-vault appcast-site run stop install install-build uninstall \
	test l10n-check clean cert setup icon preview readme-images sparkle update-test update-test-log dev-signing

# アイコンを描くスクリプトをビルドする場所
ICON_TOOL_DIR := $(DERIVED_DATA)/icon-tool

# project.yml から Pinstage.xcodeproj を作る（ファイルを足したときも、これで入る）
generate: $(SPARKLE_STAMP)
	xcodegen generate

# Sparkle（更新の仕組み）を取り寄せる。ビルドの前に自動で行うので、ふだんは自分で呼ばなくてよい。
# 取り寄せたファイルは、決めてある SHA-256 と合うことを確かめてから使う（合わなければ止まる）
sparkle: $(SPARKLE_STAMP)

$(SPARKLE_STAMP):
	rm -rf "$(SPARKLE_DIR)"
	mkdir -p "$(SPARKLE_DIR)"
	curl -fsSL -o "$(SPARKLE_DIR)/Sparkle.tar.xz" \
		"https://github.com/sparkle-project/Sparkle/releases/download/$(SPARKLE_VERSION)/Sparkle-$(SPARKLE_VERSION).tar.xz"
	echo "$(SPARKLE_SHA256)  $(SPARKLE_DIR)/Sparkle.tar.xz" | shasum -a 256 -c -
	@# 使うものだけ取り出す: アプリに入れるフレームワーク・署名と版の一覧の道具・ライセンス
	tar -xJf "$(SPARKLE_DIR)/Sparkle.tar.xz" -C "$(SPARKLE_DIR)" ./Sparkle.framework ./bin ./LICENSE
	rm "$(SPARKLE_DIR)/Sparkle.tar.xz"
	@# Sparkle のライセンスは、配るものに全文を含める決まりなので、アプリに同梱するファイルへ写す（リポジトリに入れる）
	mkdir -p Pinstage/Licenses
	cp "$(SPARKLE_DIR)/LICENSE" Pinstage/Licenses/Sparkle.txt
	touch "$@"

# 開発用の証明書があるかを確かめる（なければ止めて案内を出す）。ADHOC=1 のときは、注意を出してアドホック署名にする
dev-signing:
ifeq ($(ADHOC),1)
	@echo "注意: 証明書なし（アドホック署名）でビルドします。ビルドのたびに、アクセシビリティなどの許可を取り直すことになります。"
else
	@security find-identity -v -p codesigning 2>/dev/null | grep -qF '"$(DEV_CERT)"' || { \
		echo "開発用の証明書「$(DEV_CERT)」が、この Mac にありません。" >&2; \
		echo "最初に 1 回だけ make cert を流してください（証明書なしでビルドするときは ADHOC=1 を付ける）。" >&2; \
		exit 1; }
	@echo "署名: $(DEV_SIGN)"
endif

# 開発用（Debug）にビルドする（ID は app.nexy.Pinstage.dev・画面の名前は Pinstage Dev・開発用の証明書）
build: generate dev-signing
	$(XCODEBUILD) -configuration Debug $(DEV_SIGN_FLAGS) build
	@$(call check_dev_signed,$(APP))

# 配る版の設定（Release）でビルドする。Intel と Apple Silicon の両方で動く形にする。
# 配る版用の証明書で署名するので、金庫が開いている必要がある（make dist から使う。ひとりで流すと、署名で止まる）
release: generate
	$(XCODEBUILD) -configuration Release ONLY_ACTIVE_ARCH=NO build

# GitHub の Releases に置く DMG と zip を作る（dist/Pinstage-版.dmg・.zip・.sha256）。
# DMG は、開くと Pinstage.app とアプリケーションフォルダが並び、ドラッグで入れられる形にする。
# 配る版は、作者の金庫の中の「nexy Release Signing」で署名する（どの版も同じ証明書で署名して、更新しても許可が外れないように）。
# 金庫は scripts/vault.sh が開け（パスワードをその場で聞く）、終わったら（失敗しても）必ず閉める。
# ビルドの前に証明書があるかを、ビルドのあとに正しい証明書で署名されたかを確かめる
dist:
	./scripts/vault.sh $(MAKE) dist-in-vault

# 金庫を開けたあとの、make dist の中身（make dist と make publish から使う。ひとりでは流さない）
dist-in-vault:
	./scripts/signing-check.sh keychain "$(RELEASE_SIGN_IDENTITY)"
	$(MAKE) release
	./scripts/signing-check.sh app "$(RELEASE_APP)" "$(RELEASE_SIGN_IDENTITY)"
	mkdir -p dist
	ditto -c -k --sequesterRsrc --keepParent "$(RELEASE_APP)" "$(DIST_ZIP)"
	rm -rf dist/dmg-root
	mkdir -p dist/dmg-root
	ditto "$(RELEASE_APP)" dist/dmg-root/Pinstage.app
	ln -s /Applications dist/dmg-root/Applications
	@# macOS 26 以降は diskutil image で作る（hdiutil create は「使わなくなる」と警告が出るため）。ない版では hdiutil で作る
	rm -f "$(DIST_DMG)"
	if diskutil image create from -h >/dev/null 2>&1; then \
		diskutil image create from --format UDZO --volumeName "Pinstage" dist/dmg-root "$(DIST_DMG)"; \
	else \
		hdiutil create -volname "Pinstage" -srcfolder dist/dmg-root -ov -format UDZO "$(DIST_DMG)"; \
	fi
	rm -rf dist/dmg-root
	cd dist && shasum -a 256 "Pinstage-$(RELEASE_NAME).dmg" "Pinstage-$(RELEASE_NAME).zip" > "Pinstage-$(RELEASE_NAME).sha256"
	@echo ""
	@echo "$(DIST_DMG) と $(DIST_ZIP) を作りました（版: $(RELEASE_NAME)）"

# DMG と zip を作り、GitHub に Release（タグ v版）を作ってアップロードする（GitHub CLI を使う）。
# 説明は「この版の変更」（scripts/release-changes.md。出すたびに書き直す）と「ダウンロードと開き方」をつなげる。
# β版のときは、説明の先頭に β版の注意を付け、プレリリースにする。
#
# 入れてもらったアプリに更新を届けるため、zip に金庫の中の鍵で署名して、版の一覧（appcast.xml）を作り、
# 置き場所のリポジトリ（nexy-apps/nexy-apps.github.io）の pinstage/appcast.xml に書き込んで送る（アプリの main には何も送らない）。
# 金庫は最初に 1 回だけ開ける（パスワードを聞く）。先に、main が GitHub と同じか・この版をまだ出していないか・この版の変更に日本語と英語がそろっているかを確かめ、
# 版の一覧の置き場所を取ってくる（通信で失敗したときに、金庫を開けてビルドしたあとで止まらないように）
publish: $(SPARKLE_STAMP)
	./scripts/publish-check.sh git "$(RELEASE_NAME)"
	./scripts/publish-check.sh notes scripts/release-changes.md "$(VERSION)"
	$(MAKE) appcast-site
	./scripts/vault.sh $(MAKE) publish-in-vault

# 版の一覧の置き場所のリポジトリを、手元に取ってくる（前に取ってあれば、GitHub の最新に合わせる。歴史は要らないので最新だけ）。
# main のブランチごと合わせる（ブランチから外れた状態のままだと、あとで main を送っても版の一覧が入らないため）
appcast-site:
	if [ -d "$(APPCAST_SITE)/.git" ]; then git -C "$(APPCAST_SITE)" fetch -q --depth 1 origin main && git -C "$(APPCAST_SITE)" checkout -q -f --no-track -B main origin/main; \
	else rm -rf "$(APPCAST_SITE)" && git clone -q --depth 1 "$(APPCAST_REPO)" "$(APPCAST_SITE)"; fi

# 金庫を開けたあとの、make publish の中身（make publish から使う。ひとりでは流さない）
publish-in-vault:
	./scripts/publish-check.sh key "$(UPDATE_PUBLIC_KEY)" "$(SPARKLE_ACCOUNT)"
	$(MAKE) dist-in-vault
	( $(if $(BETA),cat scripts/release-notes-beta.md; echo;) cat scripts/release-changes.md; echo; cat scripts/release-notes.md ) > dist/release-notes.md
	mkdir -p "$(dir $(APPCAST_SITE)/$(APPCAST_FILE))"
	SPARKLE_ACCOUNT="$(SPARKLE_ACCOUNT)" ./scripts/make-appcast.sh "$(DIST_ZIP)" scripts/release-changes.md "$(RELEASE_DOWNLOAD_URL)" "$(APPCAST_SITE)/$(APPCAST_FILE)"
	gh release create "v$(RELEASE_NAME)" "$(DIST_DMG)" "$(DIST_ZIP)" "$(DIST_BASE).sha256" --repo "$(GITHUB_REPO)" \
		--target main --title "Pinstage $(RELEASE_NAME)$(if $(BETA), (β版))" $(if $(BETA),--prerelease) \
		--notes-file dist/release-notes.md
	@# 置き場所は Pin シリーズで共有するので、送る直前に最新を取り直して置き直す（ほかのアプリと同時に出してもぶつからない）
	./scripts/push-appcast.sh "$(APPCAST_SITE)" "$(APPCAST_FILE)" "chore: Pinstage の版の一覧を $(RELEASE_NAME) にする"
	@echo ""
	@echo "$(RELEASE_NAME) を公開しました。版の一覧は数分で https://nexy-apps.github.io/$(APPCAST_FILE) に出て、入れてもらったアプリに新しい版が届きます。"

# 更新を、手元で通しで試す（docs/TESTING.md の「更新を通しで試す」）。
# ふだんの Pinstage とは別の ID の試験用アプリを、開発用の証明書で 2 つの版作り、新しい版を手元のサーバーから配る（止めるときは control + C）
update-test: generate dev-signing
	SIGN_IDENTITY="$(DEV_SIGN)" UPDATE_TEST_PORT="$(UPDATE_TEST_PORT)" ./scripts/update-test.sh CODE_SIGN_STYLE=Manual $(XCODEBUILD_FLAGS)

# 更新の試験のあいだの macOS の記録を、build/update-test/system.log に書き出す
# （許可が引き継がれたか・確認の画面が出たかの裏取りと、うまくいかないときの手がかりに使う）。
# いつからの記録かは SINCE="2026-11-26 19:50:00" のように渡す（なければ、直近 30 分）
update-test-log:
	./scripts/update-test-log.sh

# 開発用（Debug。速くビルドできる）にビルドし、動いている Pinstage Dev を終了してから、DEV_APP に置き換えて起動する
# （make install と同じ場所なので、中身は最後に流した make run か make install のもの）。
# 終了した直後は、Launch Services がまだ「動いている」と思っていて、open が
# 「_LSOpenURLsWithCompletionHandler() failed with error -600」で失敗することがあるので、少し待ってやり直す
# （何度やっても起動できないときだけ、最後の open のエラーをそのまま出す）
run: build stop
	@$(call place_dev_app,$(APP))
	@opened=""; for i in 1 2 3 4 5; do open "$(DEV_APP)" 2>/dev/null && { opened=1; break; }; sleep 0.5; done; \
	[ -n "$$opened" ] || open "$(DEV_APP)"
	@echo "$(DEV_APP) を起動しました（版 $(VERSION)）"

# 動いている開発のビルド（Pinstage Dev）を終了する（配る版の Pinstage は止めない）。
# 何を止めたかを出し、8 秒たっても終わらなければ強制終了する（終わらないまま make run の open に進むと、
# 古い Pinstage Dev が前に出るだけで、新しいビルドに入れ替わらないため）。
# pid は、lsappinfo の「"pid"=123」（前の macOS）と「pid = 123 …」（いまの macOS。同じ行に Arch=… などが続く）の
# どちらの形からも、数字だけを取る（前は「最後の = のあと」を取っていて、いまの macOS では pid が読めず、止まっていなかった）。
# 日本語のすぐ前の変数は $${pids} のように波かっこで囲む（macOS の /bin/sh の bash 3.2 は、UTF-8 では後ろの「。」の頭のバイトまで
# 変数の名前として読み、pid が消えて文字化けする）
stop:
	-@pids=""; \
	for asn in $$(lsappinfo find bundleid=$(DEV_BUNDLE_ID) 2>/dev/null); do \
		pid=$$(lsappinfo info -only pid "$$asn" 2>/dev/null | sed -n 's/.*pid"* *= *\([0-9][0-9]*\).*/\1/p' | head -1); \
		[ -n "$$pid" ] && pids="$$pids $$pid"; \
	done; \
	if [ -z "$$pids" ]; then echo "動いている Pinstage Dev はありません（配る版の Pinstage は止めません）"; exit 0; fi; \
	echo "Pinstage Dev を終了します（pid$${pids}。配る版の Pinstage は止めません）"; \
	kill $$pids 2>/dev/null; \
	for i in $$(seq 1 80); do $(DEV_RUNNING) || exit 0; sleep 0.1; done; \
	echo "8 秒たっても終了しないので、強制終了します（pid$${pids}）"; \
	kill -9 $$pids 2>/dev/null; \
	for i in $$(seq 1 30); do $(DEV_RUNNING) || exit 0; sleep 0.1; done; \
	echo "Pinstage Dev を終了できませんでした。アクティビティモニタで終了してから、もう一度流してください" >&2

# 配る版と同じ作り（project.yml の Install）でビルドし、make run と同じ DEV_APP に置き換える（起動はしない）。
# ID は app.nexy.Pinstage.dev・開発用の証明書なので、配る版の Pinstage とは別のアプリとして並ぶ。
# make run で入れたものと ID・証明書が同じなので、どちらで入れ直しても許可は引き継がれる。
# 動いている Pinstage Dev は、ビルドが終わってから止める
install: install-build stop
	@$(call place_dev_app,$(INSTALL_BUILT_APP))
	@echo ""
	@echo "$(DEV_APP) に入れました。アプリケーションフォルダから Pinstage Dev を開いてください。"

install-build: generate dev-signing
	$(XCODEBUILD) -configuration Install ONLY_ACTIVE_ARCH=NO $(DEV_SIGN_FLAGS) build
	@$(call check_dev_signed,$(INSTALL_BUILT_APP))

# アプリケーションフォルダから Pinstage Dev を消す（make run・make install のどちらで入れたものも。グループと設定は残る）
uninstall: stop
	@$(call unregister_app,$(DEV_APP))
	rm -rf "$(DEV_APP)"

# テストを動かす（アプリは起動しない。PinstageCore の swift test で流すので、署名は要らない）。
# AI の作業環境の砂場では、swift test がそのままでは動かないので、いつも砂場の中でも動く形
# （--disable-sandbox・モジュールのキャッシュの場所）で流す（ふつうのターミナルでも結果は変わらない。git hooks から流れるときも同じ）
SWIFT_TEST_FLAGS ?= --disable-sandbox -Xswiftc -disable-sandbox
export CLANG_MODULE_CACHE_PATH ?= $(or $(TMPDIR),/tmp)/clang-module-cache
test:
	cd PinstageCore && swift test $(SWIFT_TEST_FLAGS)

# 画面の言葉の訳の抜け・既定値との食い違いを確かめる（開発用にビルドしてから、翻訳表 Pinstage/Localizable.xcstrings と比べる）。
# 未登録キー・英語の未翻訳（空訳／空白のみ／state != translated／variations・substitutions・%#@name@ 不整合）・ファイル間の defaultValue 食い違い・ja 上書きの食い違い・未使用キーを検出する。
# 「ショートカット」アプリ・Siri の言い方（Pinstage/AppShortcuts.xcstrings）は、引数のある言い方がビルドの一覧に出ないので、ここでは見ない（言い方を変えたら手で直す）
L10N_TOOL := $(DERIVED_DATA)/l10n-tool/check-localizations
l10n-check: build $(L10N_TOOL)
	$(L10N_TOOL) $(DERIVED_DATA)/Build/Intermediates.noindex/Pinstage.build/Debug/Pinstage.build/Objects-normal/* Pinstage/Localizable.xcstrings

# 訳の抜けを確かめる道具（スクリプトが変わったときだけ、ビルドし直す）
$(L10N_TOOL): scripts/check-localizations.swift
	mkdir -p $(@D)
	swiftc -module-cache-path $(@D)/cache $< -o $@

# 最初に 1 回だけ流す: GitHub に送る前（push の前）に自動テストを流す git hooks（.githooks/pre-push）を有効にする
setup:
	git config core.hooksPath .githooks
	@echo "git hooks を有効にしました。git push の前に make test が流れます。"

clean:
	rm -rf $(DERIVED_DATA) PinstageCore/.build build/update-test $(APPCAST_SITE)

# 画面の見た目を、見本のデータで画像に描き出す（アプリを起動せずに見た目を確かめる。build/preview に書き出す）。
# ストリップ（見た目ごと。左に置いたとき・下に置いたとき・アイコンの並びを 1 列まで狭めたとき）と、グループの編集画面・型の編集画面・検索・設定のタブ（一般・ウインドウバー・ウインドウスイッチャー・型・ショートカット・自動化）
PREVIEW_LOOKS := grid gridLarge list listLarge thumbnail thumbnailLarge
PREVIEW_VIEWS := groupEditor layoutEditor search desktopPicker desktopOverview desktopOverviewIcons desktopOverviewThumbnails desktopDisplayGroups layouts general strip switcher shortcuts automation
preview: build
	mkdir -p build/preview
	@for look in $(PREVIEW_LOOKS); do \
		"$(APP)/Contents/MacOS/Pinstage" --render-strip-preview "build/preview/strip-$$look.png" $$look 230 >/dev/null 2>&1; \
		"$(APP)/Contents/MacOS/Pinstage" --render-strip-preview "build/preview/strip-bottom-$$look.png" $$look 1280 normal bottom >/dev/null 2>&1; \
	done
	@for look in grid gridLarge; do \
		"$(APP)/Contents/MacOS/Pinstage" --render-strip-preview "build/preview/strip-$$look-1column.png" $$look 52 >/dev/null 2>&1; \
	done
	@for view in $(PREVIEW_VIEWS); do \
		"$(APP)/Contents/MacOS/Pinstage" --render-view-preview "build/preview/view-$$view.png" $$view >/dev/null 2>&1; \
	done
	@"$(APP)/Contents/MacOS/Pinstage" --render-strip-preview "build/preview/strip-desktopDisplayGroups.png" grid 230 desktopDisplayGroups >/dev/null 2>&1
	@echo "build/preview に書き出しました"

# README の見本の画像を作り直す（見た目を変えたとき。docs/images に書き出す。Pinshelf・Pinshot と同じ考え方）。
# ウインドウバーとウインドウスイッチャーは、make preview と同じく、開発用のビルドで見本のデータを描く（画面には出さない）
readme-images: build
	"$(APP)/Contents/MacOS/Pinstage" --render-readme-images docs/images

# アプリのアイコンを描き直す（scripts/make-app-icon.swift を変えたとき。Pinstage/Assets.xcassets に書き出す）。
# 補助の道具も、開発用の証明書で署名する（アドホック署名にするのは ADHOC=1 のときだけ）
icon: dev-signing
	mkdir -p $(ICON_TOOL_DIR)
	swiftc -O -module-cache-path $(ICON_TOOL_DIR)/cache scripts/make-app-icon.swift -o $(ICON_TOOL_DIR)/make-app-icon
	codesign -f -s "$(DEV_SIGN)" $(ICON_TOOL_DIR)/make-app-icon
	$(ICON_TOOL_DIR)/make-app-icon

# 開発用の証明書（DEV_CERT。作者は「nexy Dev Signing」）を作る（最初に一度だけ。あれば作らず、その SHA-1 を出す。
# 途中で、Mac のログインパスワードを聞かれる）。配る版用の証明書と金庫は別のもので、作者だけが持つ（Pinshelf の scripts/create-nexy-keys.sh で作った）
cert:
	./scripts/create-signing-cert.sh "$(DEV_CERT)"
