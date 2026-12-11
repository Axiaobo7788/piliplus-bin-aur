# PiliPlus / PiliNara AUR

`piliplus-bin` 与 `pilinara-bin` 的 AUR 打包仓库，定时检测上游 Release 并自动同步至 AUR。

## 软件包

| 包名 | 上游项目 | 架构 |
| --- | --- | --- |
| `piliplus-bin` | [bggRGjQaUbCoE/PiliPlus](https://github.com/bggRGjQaUbCoE/PiliPlus) | `x86_64` |
| `pilinara-bin` | [Starfallan/PiliNara](https://github.com/Starfallan/PiliNara) | `x86_64` |

## 推荐：archlinuxcn 仓库

Arch Linux 用户推荐直接通过 [archlinuxcn](https://www.archlinuxcn.org/archlinux-cn-repo-and-mirror/) 仓库安装预编译的 `piliplus` / `pilinara`（仓库配置方法见链接）。本仓库的 `piliplus-bin` / `pilinara-bin` 主要面向 Manjaro 等衍生发行版用户，以避免添加 archlinuxcn 仓库可能带来的预期外系统兼容性风险。

## 安装

```bash
yay -S piliplus-bin
yay -S pilinara-bin
```

## 许可证

* 本仓库脚本：[GPL-3.0-only](https://www.gnu.org/licenses/gpl-3.0.html)
* AUR 打包文件：`0BSD`
