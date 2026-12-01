<div align="center">

![Payamzone Animated Banner](images/payamzone-banner.svg)

<br/>

[![Typing SVG](https://readme-typing-svg.demolab.com?font=Inter&weight=700&size=22&duration=2800&pause=1000&color=38BDF8&center=true&vCenter=true&width=720&lines=Payamzone+%E2%80%94+Every+moment%2C+connected.;Real-Time+Socket.IO+%E2%80%A2+Offline+SQLite+Queue+%E2%80%A2+Auto+Room+Sync;Light%2C+Dark+%26+6+Custom+Color+Themes;Developed+by+Sayed+Mohammad+Hashimi+(Engineer+Hashimi))](https://git.io/typing-svg)

<p>
  <img src="https://img.shields.io/badge/Flutter-3.x-02569B?style=for-the-badge&logo=flutter&logoColor=white" alt="Flutter" />
  <img src="https://img.shields.io/badge/Dart-3.12+-0175C2?style=for-the-badge&logo=dart&logoColor=white" alt="Dart" />
  <img src="https://img.shields.io/badge/Socket.IO-Real--Time-010101?style=for-the-badge&logo=socket.io&logoColor=white" alt="Socket.IO" />
  <img src="https://img.shields.io/badge/SQLite-Offline--First-003B57?style=for-the-badge&logo=sqlite&logoColor=white" alt="SQLite" />
  <img src="https://img.shields.io/badge/Auth-JWT%20%2B%20Refresh-10B981?style=for-the-badge&logo=jsonwebtokens&logoColor=white" alt="JWT Auth" />
</p>

</div>

---

## ✨ About Payamzone

**Payamzone** is a modern, responsive, offline-capable real-time messaging application built with **Flutter** and **Dart**. Designed for reliability and speed, it keeps conversations synchronized across poor or intermittent connections while offering a refined, customizable interface.

### 🚀 Key Features

| Feature | Description |
| :--- | :--- |
| ⚡ **Real-Time Messaging** | Live Socket.IO delivery with instant message acknowledgment (`pending` → `sending` → `sent` / `failed` retry). |
| 📴 **Offline-First SQLite Queue** | Messages queued locally in SQLite (WAL mode + indexed queries) send automatically as soon as connectivity returns. |
| 🔄 **Automatic Room Sync** | Auto-updates rooms in real time via Socket.IO lifecycle events, incoming uncached-room messages, app resume, and background polling. |
| 🕒 **True Chronological Ordering** | Normalizes mixed server date formats (ISO-8601, SQL timestamps, RFC-1123 GMT, epochs) to UTC with smart scroll preservation. |
| 🎨 **Light, Dark & 6 Color Themes** | Live preview Settings page with persistent **Light / Dark / System** mode and 6 curated color themes (*Azure Pulse*, *Emerald Mint*, *Royal Violet*, *Sunset Amber*, *Crimson Rose*, *Cobalt Indigo*). |
| 🔐 **Secure Session Management** | Encrypted token storage via `flutter_secure_storage`, single-flight JWT refresh on `401`, and automatic session-expiry recovery. |

---

## 🏗️ Architecture Overview

```mermaid
flowchart LR
    UI["Flutter UI Screens\n(Chats, Contacts, Chat, Profile, Settings)"] --> Provider["State Management\n(ChatData & ThemeController)"]
    Provider --> Store["SQLite Local Store\n(WAL, Indexed, Batch Upserts)"]
    Provider --> Net["Network Layer\n(REST + JWT Refresh)"]
    Net --> Socket["Socket.IO Client\n(Live Messages & Room Sync)"]
    Socket <--> Server["Backend Server\n(REST API + WebSockets)"]
    Net <--> Server
```

---

## 🛠️ Tech Stack

- **Mobile Framework:** Flutter & Dart
- **State Management:** Provider (`ChangeNotifier`, `Selector`)
- **Local Persistence:** `sqflite` / `sqflite_common_ffi` (Schema v4, WAL mode, batch transactions)
- **Networking & Real-Time:** `http`, `socket_io_client`, `internet_connection_checker_plus`
- **Security:** `flutter_secure_storage` (JWT access & refresh tokens)
- **UI & Icons:** Material 3, custom `ThemeExtension` (`AppPalette`), `font_awesome_flutter`

---

## 📦 Getting Started

```bash
# 1. Install dependencies
flutter pub get

# 2. Analyze code
flutter analyze

# 3. Run automated unit & widget tests
flutter test

# 4. Run the application
flutter run
```

---

## 👨‍💻 About the Developer

<table width="100%">
  <tr>
    <td width="150" align="center" valign="top">
      <img src="images/author-avatar.png" width="120" style="border-radius: 50%;" alt="Sayed Mohammad Hashimi" />
      <br/><br/>
      <b>Engineer Hashimi</b>
      <br/>
      <sub>🇦🇫 Afghanistan</sub>
    </td>
    <td valign="top">
      <h3>Sayed Mohammad Hashimi</h3>
      <p>
        <b>Software Engineering Student &amp; Aspiring AI Engineer</b><br/>
        Currently a third-semester Computer Science student at <b>Kabul University</b> (Faculty of Computer Science, Software Engineering Department). Graduated from <b>Mahmood Tarzi High School</b> (2024) with a <b>Kankoor score of 340/360</b>.
      </p>
      <blockquote>
        <i>"My ambition is to become a professional Software Engineer and AI Engineer, developing intelligent models, applications, and innovative technological solutions that address real-world challenges, empower communities, and contribute to a better future."</i>
      </blockquote>
    </td>
  </tr>
</table>

### 🧠 Technical Skills
- **Languages:** Python *(strongest, ~2 years)*, Java, Dart, HTML, CSS
- **Backend & Real-Time:** Django, Django REST Framework, Flask, REST APIs, JWT Authentication, WebSockets, Django Channels
- **Mobile:** Flutter, Dart
- **Databases & Tools:** SQL, MySQL, PostgreSQL, SQLite, Git & GitHub
- **AI & Machine Learning:** Supervised ML, Linear/Logistic Regression, KNN, Neural Networks, TensorFlow, XGBoost, NumPy, Pandas, Matplotlib, SciPy, Numba, OpenCV & MediaPipe
- **CS & Mathematics:** Data Structures & Algorithms, A* Search, Genetic Algorithms, Backtracking, Greedy & Graph Algorithms, Linear Algebra, Probability, Calculus

### 📜 Courses & Certifications
- **Supervised Machine Learning: Regression and Classification** — *Coursera*
- **Advanced Learning Algorithms** — *Coursera*
- Completed a Python programming challenge initiative and a related Stanford course

### 🛠️ Featured Projects
1. **Payamzone** — Real-time offline-first Flutter chat application with custom themes & auto-syncing rooms.
2. **Veylo – Chat Application** — Flutter mobile chat application focused on real-time communication.
3. **Chat Application Backend** — Django, Django REST Framework, Django Channels & WebSockets backend with auth & DB integration.
4. **Portfolio Blog** — Flask, PostgreSQL, HTML, CSS & Bootstrap web application.
5. **Computer Vision Project** — Python face tracking & hand tracking powered by OpenCV and MediaPipe.
6. **Additional Platforms** — Electronic library platform, Django web applications, and authentication-driven REST APIs.

### 🌱 Interests & Vision
- **Interests:** Artificial Intelligence, Machine Learning, NLP, Deep Learning, Computer Vision, Backend & Software Engineering, Chess, and Anime.
- **Current Focus:** Mastering Django & Flutter architecture, Data Engineering, MLOps, Large Language Models (LLMs), Retrieval-Augmented Generation (RAG), and AI Agents.
- **Long-Term Goal:** Global remote software/AI engineering and postgraduate studies (such as in the United States or Japan) to build impactful, life-improving technology.

---

<div align="center">
  <sub>Crafted with ❤️ · <b>developed by hashimi</b></sub>
</div>
