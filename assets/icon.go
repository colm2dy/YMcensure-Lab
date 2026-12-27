package assets

import _ "embed"

// Монохромный YMc для трея/строки меню. Белая и чёрная маски для разных тем;
// paused — приглушённая маска, когда подмена не работает.

// BrandIcon возвращает отдельный цветной значок самого приложения.
//go:embed brand.ico
var brandIcon []byte

func BrandIcon() []byte { return brandIcon }

//go:embed icon_white.ico
var iconWhite []byte

//go:embed icon_white_paused.ico
var iconWhitePaused []byte

//go:embed icon_black.ico
var iconBlack []byte

//go:embed icon_black_paused.ico
var iconBlackPaused []byte

// Icon возвращает .ico логотипа под тему (dark — тёмная) и состояние подмены.
func Icon(dark, active bool) []byte {
	switch {
	case dark && active:
		return iconWhite
	case dark:
		return iconWhitePaused
	case active:
		return iconBlack
	default:
		return iconBlackPaused
	}
}
