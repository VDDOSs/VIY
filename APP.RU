import streamlit as st
import requests
import json
import time
import base64

st.set_page_config(page_title="AI Студия", page_icon="✨", layout="wide")

st.markdown("""
<style>
.stApp { background: radial-gradient(circle at 15% 10%, #1e1b4b 0%, #0f172a 45%, #020617 100%); color: #e2e8f0; }
h1, h2, h3 { color: #f8fafc !important; }
header { background: transparent !important; }
section[data-testid="stSidebar"] { background: rgba(15,23,42,0.85); border-right: 1px solid rgba(148,163,184,0.15); }
.card { background: rgba(30,41,59,0.55); border: 1px solid rgba(99,102,241,0.25); border-radius: 16px; padding: 20px; margin-bottom: 16px; }
.stButton > button { background: linear-gradient(135deg, #6366f1, #a855f7); color: white !important; border: none; border-radius: 12px; padding: 10px 22px; font-weight: 600; }
.stButton > button:hover { transform: translateY(-2px); filter: brightness(1.1); }
.stTextInput > div > div > input, .stTextArea > div > textarea { background: rgba(15,23,42,0.7) !important; border: 1px solid rgba(99,102,241,0.35) !important; border-radius: 10px !important; color: #f1f5f9 !important; }
.stTabs [data-baseweb="tab-list"] { gap: 8px; background: rgba(30,41,59,0.5); padding: 6px; border-radius: 12px; }
.stTabs [data-baseweb="tab"] { border-radius: 8px; padding: 8px 20px; color: #94a3b8; font-weight: 600; }
.stTabs [aria-selected="true"] { background: linear-gradient(135deg, #6366f1, #a855f7) !important; color: white !important; }
.stChatMessage { background: rgba(30,41,59,0.6) !important; border-radius: 14px !important; }
.hero-title { font-size: 42px; font-weight: 800; background: linear-gradient(135deg, #818cf8, #e879f9, #f472b6); -webkit-background-clip: text; -webkit-text-fill-color: transparent; text-align: center; }
.hero-sub { color: #94a3b8; text-align: center; margin-bottom: 20px; }
</style>
""", unsafe_allow_html=True)

DEEPSEEK_KEY = st.secrets.get("DEEPSEEK_KEY", "")
KB_API_KEY   = st.secrets.get("KB_API_KEY", "")
KB_SECRET    = st.secrets.get("KB_SECRET_KEY", "")

FUSION_RUN    = "https://api.fusionbrain.ai/web/api/v1/text2image/run"
FUSION_STATUS = "https://api.fusionbrain.ai/web/api/v1/text2image/status/{}"


def generate_image(prompt, width=1024, height=1024):
    headers = {"X-Key": f"Key {KB_API_KEY}", "X-Secret": f"Secret {KB_SECRET}"}
    params = {
        "type": "GENERATE", "numImages": 1, "width": width, "height": height,
        "generateParams": {"query": prompt},
    }
    files = {"params": (None, json.dumps(params), "application/json")}
    try:
        r = requests.post(FUSION_RUN, headers=headers, files=files, timeout=60)
    except Exception as e:
        return None, f"Сеть: {e}"
    if r.status_code != 200:
        return None, f"API {r.status_code}: {r.text[:200]}"
    uuid = r.json().get("uuid")
    if not uuid:
        return None, "Нет uuid"
    for _ in range(90):
        time.sleep(2)
        try:
            sr = requests.get(FUSION_STATUS.format(uuid), headers=headers, timeout=30)
        except Exception:
            continue
        if sr.status_code != 200:
            continue
        data = sr.json()
        if data.get("status") == "DONE":
            imgs = data.get("images") or []
            if not imgs:
                return None, "Пустой ответ"
            return base64.b64decode(imgs[0]), None
        if data.get("status") == "FAIL":
            return None, data.get("errorDescription", "Ошибка генерации")
    return None, "Таймаут"


def chat_deepseek(messages):
    r = requests.post(
        "https://api.deepseek.com/chat/completions",
        headers={"Authorization": f"Bearer {DEEPSEEK_KEY}", "Content-Type": "application/json"},
        json={"model": "deepseek-chat", "messages": messages},
        timeout=120,
    )
    if r.status_code != 200:
        raise RuntimeError(f"DeepSeek {r.status_code}: {r.text[:200]}")
    return r.json()["choices"][0]["message"]["content"]


with st.sidebar:
    st.markdown("### ⚙️ Статус")
    st.write(("🟢" if DEEPSEEK_KEY else "🔴") + " DeepSeek")
    st.write(("🟢" if (KB_API_KEY and KB_SECRET) else "🔴") + " Kandinsky")
    st.markdown("---")
    st.caption("Streamlit · DeepSeek · FusionBrain")

st.markdown('<div class="hero-title">✨ AI Студия</div>', unsafe_allow_html=True)
st.markdown('<div class="hero-sub">Чат + генерация картинок</div>', unsafe_allow_html=True)

tab_chat, tab_img = st.tabs(["💬 Чат", "🎨 Картинка"])

with tab_chat:
    if not DEEPSEEK_KEY:
        st.error("DEEPSEEK_KEY не задан в Secrets")
    else:
        if "messages" not in st.session_state:
            st.session_state.messages = [{"role": "system", "content": "Ты полезный ассистент."}]
        for msg in st.session_state.messages[1:]:
            with st.chat_message(msg["role"]):
                st.markdown(msg["content"])
        if prompt := st.chat_input("Напишите сообщение..."):
            st.session_state.messages.append({"role": "user", "content": prompt})
            with st.chat_message("user"):
                st.markdown(prompt)
            with st.chat_message("assistant"):
                with st.spinner("Думаю..."):
                    try:
                        ans = chat_deepseek(st.session_state.messages)
                        st.markdown(ans)
                        st.session_state.messages.append({"role": "assistant", "content": ans})
                    except Exception as e:
                        st.error(str(e))
        if st.button("🧹 Очистить"):
            st.session_state.messages = [{"role": "system", "content": "Ты полезный ассистент."}]
            st.rerun()

with tab_img:
    if not (KB_API_KEY and KB_SECRET):
        st.error("KB_API_KEY / KB_SECRET_KEY не заданы в Secrets")
    else:
        prompt = st.text_area("📝 Описание", placeholder="рыжий кот в космосе, киберпанк, 4k", height=120)
        c1, c2 = st.columns(2)
        with c1:
            width = st.select_slider("Ширина", [512, 768, 1024], value=1024)
        with c2:
            height = st.select_slider("Высота", [512, 768, 1024], value=1024)
        if st.button("✨ Сгенерировать", type="primary", use_container_width=True):
            if not prompt.strip():
                st.warning("Введите описание")
            else:
                with st.spinner("🎨 Рисую..."):
                    img_bytes, err = generate_image(prompt, width, height)
                if err:
                    st.error(f"❌ {err}")
                else:
                    st.image(img_bytes, caption=prompt, use_container_width=True)
                    st.download_button(
                        "💾 Скачать PNG", data=img_bytes,
                        file_name="generated.png", mime="image/png",
                        use_container_width=True,
                    )
