<div align="center">
  <!-- Логотип Magisk (высота 100px) -->
  <img src="https://raw.githubusercontent.com/topjohnwu/Magisk/master/docs/images/logo.png" height="100" alt="Magisk Logo" />
  &nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp; <!-- Пробелы для отступа -->
  <!-- Логотип Android (высота 100px) -->
  <img src="https://cdn.jsdelivr.net/gh/devicons/devicon@latest/icons/android/android-original.svg" height="100" alt="Android Logo" />
  
  <h1>OptiX Omni</h1>
  <p><b>Мощный модуль оптимизации и тонкой настройки Android с современным WebUI.</b></p>
 
  <!-- Бейджи в стиле топовых модулей -->
  <a href="https://github.com/Froldikk/Optix_Omni/releases/latest">
    <img src="https://img.shields.io/github/v/release/Froldikk/Optix_Omni?style=for-the-badge&color=blue&logo=github" alt="Latest Release">
  </a>
  <a href="https://github.com/topjohnwu/Magisk">
    <img src="https://img.shields.io/badge/Magisk-Supported-00AF9C?style=for-the-badge&logo=android" alt="Magisk">
  </a>
  <a href="https://kernelsu.org/">
    <img src="https://img.shields.io/badge/KernelSU-Supported-orange?style=for-the-badge" alt="KernelSU">
  </a>
  <a href="https://github.com/bmax121/APatch">
    <img src="https://img.shields.io/badge/APatch-Supported-purple?style=for-the-badge" alt="APatch">
  </a>
  <a href="LICENSE">
    <img src="https://img.shields.io/badge/License-GPL--3.0-lightgrey?style=for-the-badge" alt="License">
  </a>
</div>

<br/>

> **OptiX Omni** создан для того, чтобы выжать максимум из вашего устройства без лишних сложностей. Забудьте о ручном редактировании системных файлов — всё управление происходит через удобный интерфейс.

---

## ✨ Ключевые особенности

*   🧠 **Автоопределение устройства**: Адаптивные режимы для **Infinix (Transsion / MTK / XOS)**, **Google Pixel (Tensor)** и универсальный **AOSP**-режим без вмешательства в Play Integrity и LTPO на Pixel.
*   ⚡ **Производительность и плавность**: 3 профиля (Баланс / Игры / Автономность), настройка `uclamp`, планировщика, ZRAM, I/O, частоты экрана и скорости системных анимаций (включая прямой Binder-фикс для XOS).
*   📊 **Древо ОЗУ и менеджер процессов**: Наглядная разбивка потребления памяти в реальном времени и возможность поставить на паузу (`SIGSTOP`), остановить или отключить фоновые процессы (с защитой системных служб).
*   🎬 **Кастомизация загрузки**: Смена `bootanimation` и `shutdownanimation`, конвертация собственного видео (`.mp4`) в готовый архив анимации прямо в WebUI и безопасная прошивка MTK Boot Logo (только на устройствах с `logo.bin`).
*   🛡 **Безопасность и WebUI**: Встроенный **Bootloop Protector** (автооткат при сбое загрузки), живая телеметрия, работа через локальный WebUI (`http://127.0.0.1:8888`) и напрямую из **KsuWebUI / MMRL**.

## 📱 Скриншоты интерфейса

<div align="center">
  <img src="screenshots/screen1.png" width="30%" />
  <img src="screenshots/screen2.png" width="30%" />
  <img src="screenshots/screen3.png" width="30%" />
  <br/>
  <img src="screenshots/screen4.png" width="30%" />
  <img src="screenshots/screen5.png" width="30%" />
  <img src="screenshots/screen6.png" width="30%" />
</div>

## 📲 Совместимость

| Компонент | Поддержка |
| :--- | :--- |
| **Root-менеджеры** | Magisk (v24.0+), KernelSU, APatch |
| **Android** | 10 — 16  |
| **Архитектура** | arm64-v8a |

## 🚀 Установка

1. Скачайте последний **ZIP-архив** из раздела [**Releases**](https://github.com/Froldikk/Optix_Omni/releases/latest).
2. Откройте ваш Root-менеджер (Magisk / KernelSU / APatch).
3. Перейдите в раздел **«Модули»** (Modules).
4. Нажмите **«Установить из хранилища»** и выберите скачанный файл.
5. После завершения установки нажмите **«Перезагрузить»**.

## ⚙️ Как открыть WebUI

После перезагрузки зайдите в менеджер root-прав, найдите **OptiX Omni** в списке модулей и нажмите кнопку **«Действие» (Action)** или **«Открыть WebUI»**.

## 🐞 Обратная связь

Если вы столкнулись с проблемой, можете написать мне в телеграмм @Froldik

<div align="center">
  <sub>Сделано с использованием искуственного интелекта. Отрицать не стану. <a href="https://github.com/Froldikk">Froldikk</a></sub>
</div>
