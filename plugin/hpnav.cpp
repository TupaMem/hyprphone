// hyprphone: Hyprland draws an app's windows where the shell's card is, as Android's
// compositor moves the live window under the finger. The shell (panels/Recents) says
//   hl.plugin.hpnav.set("0xADDR 0xADDR", factor, x, y, top, dim)   each frame of a gesture
//   hl.plugin.hpnav.clear()                                   the windows are themselves
//   hl.plugin.hpnav.kbd(top, factor, x, y, alpha, ...)   the on-screen keyboard, one per card
//   hl.plugin.hpnav.kbdclear()
// x, y: the card's corner; top: where the windows' area starts; all in logical px.
// dim: how dark the desktop behind the windows is, 0..1; only the compositor can put it there.
#include <hyprland/src/plugins/PluginAPI.hpp>
#include <hyprland/src/event/EventBus.hpp>
#include <hyprland/src/render/Renderer.hpp>
#include <hyprland/src/render/Context.hpp>
#include <hyprland/src/render/pass/RectPassElement.hpp>
#include <hyprland/src/render/pass/RendererHintsPassElement.hpp>
#include <hyprland/src/desktop/state/FocusState.hpp>
#include <hyprland/src/desktop/view/window/Window.hpp>
#include <hyprland/src/desktop/view/LayerSurface.hpp>
#include <hyprland/src/desktop/view/WLSurface.hpp>
#include <hyprland/src/protocols/core/Compositor.hpp>
#include <hyprland/src/render/pass/TexPassElement.hpp>
#include <hyprland/src/managers/SessionLockManager.hpp>
#include <hyprland/src/output/Monitor.hpp>
#include <format>
#include <string>
#include <vector>
extern "C" {
#include <lua.h>
}

static std::string         addresses;
static float               factor = 1, cardX, cardY, areaTop, dim;
static CHyprSignalListener stageListener;
struct SCard {
    float factor, x, y, alpha;
};
static std::vector<SCard>  kbdCards;
static float               kbdTop;
static bool                kbdOn;
static CBox                kbdHome; // where the real keyboard is, while it is kept out of the way

static void redraw() {
    if (const auto monitor = Desktop::focusState()->monitor())
        g_pHyprRenderer->damageMonitor(monitor);
}

// The keyboard is a layer above everything and no hint reaches a layer alone. So it is made
// clear and its picture drawn last, over the shell's cards. Meanwhile it is also moved off the
// screen, or a touch would still type on it.
static PHLLS keyboard(PHLMONITOR monitor) {
    for (auto const& level : monitor->m_layerSurfaceLayers) {
        for (auto const& ref : level) {
            const auto layer = ref.lock();
            if (layer && layer->mapped() && (layer->m_namespace == "hyprphone-keyboard" || layer->m_namespace == "osk"))
                return layer;
        }
    }
    return nullptr;
}

static constexpr double AWAY = 100000;

static void keyboardAway(bool away) {
    const auto monitor = Desktop::focusState()->monitor();
    const auto layer   = monitor ? keyboard(monitor) : nullptr;
    if (!layer)
        return;
    const bool is = layer->m_geometry.y >= AWAY / 2;
    if (away && is && layer->alpha().get(0)->value() == 0)
        return; // asked every frame: touching it again would damage, and so draw, forever
    if (away && !is) { // the first time, or Hyprland has arranged the layers again
        kbdHome = layer->m_geometry;
        layer->m_geometry.y += AWAY;
    } else if (!away && is)
        layer->m_geometry = kbdHome;
    // a commit while it was away also sent its drawn position there: bring that back at once
    if (!away)
        layer->positionAnimation()->setValueAndWarp(layer->m_geometry.pos());
    layer->alpha().get(0)->setValueAndWarp(away ? 0 : 1);
}

static void drawKeyboard(PHLMONITOR monitor, auto& pass) {
    // the last picture of it: a card keeps its keyboard after the real one has closed
    static decltype(CTexPassElement::SRenderData::tex) picture;
    static CBox                                        box;
    const auto layer = keyboard(monitor);
    if (layer && layer->wlSurface() && layer->wlSurface()->resource() && layer->wlSurface()->resource()->m_current.texture) {
        picture = layer->wlSurface()->resource()->m_current.texture;
        box     = layer->m_geometry.y >= AWAY / 2 ? kbdHome : layer->m_geometry;
    }
    if (!picture)
        return;
    const auto  at = box.pos() - monitor->m_position;
    const float s  = monitor->m_scale;
    for (auto const& card : kbdCards) {
        CTexPassElement::SRenderData data;
        data.tex = picture;
        data.box = CBox{(card.x + at.x * card.factor) * s, (card.y + (at.y - kbdTop) * card.factor) * s, box.w * card.factor * s, box.h * card.factor * s};
        data.a   = card.alpha;
        pass.add(makeUnique<CTexPassElement>(std::move(data)));
    }
}

// Hyprland skips what an opaque window covers by where the window was, not where the hint
// draws it: with two of them that left stale pixels. No such culling while windows are moved.
class CMovedHint : public CRendererHintsPassElement {
  public:
    using CRendererHintsPassElement::CRendererHintsPassElement;
    bool disableSimplification(Render::CRenderContext&) override {
        return true;
    }
};

static void onStage(Event::SRenderStageEvent e) {
    if ((addresses.empty() && !kbdOn) || !e.context || !e.monitor ||
        (e.stage != RENDER_PRE_WINDOWS && e.stage != RENDER_LAST_MOMENT && e.stage != RENDER_PRE_WINDOW && e.stage != RENDER_POST_WINDOW))
        return;
    auto& ctx = e.context->get();
    // Only the screen is moved: the cards' own pictures of the windows stay whole (a window's
    // capture is told only by its mode, m_renderingCapture is for workspaces).
    if (ctx.m_mode != Render::RENDER_MODE_NORMAL || ctx.m_renderingCapture || ctx.m_renderingSnapshot)
        return;
    auto& pass = ctx.m_currentPass ? *ctx.m_currentPass : ctx.m_pass;
    if (e.stage == RENDER_LAST_MOMENT) {
        if (kbdOn && !g_pSessionLockManager->isSessionLocked())
            drawKeyboard(e.monitor, pass);
        return;
    }
    if (e.stage == RENDER_PRE_WINDOWS) {
        // one keyboard only: a real one that comes up meanwhile waits behind its picture
        if (kbdOn)
            keyboardAway(true);
        if (dim > 0) {
            CRectPassElement::SRectData shade;
            shade.box   = CBox{{}, e.monitor->m_transformedSize};
            shade.color = CHyprColor(0, 0, 0, dim);
            pass.add(makeUnique<CRectPassElement>(shade));
        }
        return;
    }
    const auto window = ctx.m_data.currentWindow.lock();
    if (!window || addresses.find(std::format("0x{:x} ", reinterpret_cast<uintptr_t>(window.get()))) == std::string::npos)
        return;

    Render::SRenderModifData modif;
    if (e.stage == RENDER_PRE_WINDOW) {
        const float s = e.monitor->m_scale;
        // applied as (p + move) * factor: (0, top) lands on the card's corner
        modif.modifs.emplace_back(Render::SRenderModifData::RMOD_TYPE_TRANSLATE, Vector2D(cardX * s / factor, cardY * s / factor - areaTop * s));
        modif.modifs.emplace_back(Render::SRenderModifData::RMOD_TYPE_SCALE, factor);
    }
    pass.add(makeUnique<CMovedHint>(CRendererHintsPassElement::SData{modif}));
}

static int set(lua_State* L) {
    const char* list = lua_tostring(L, 1);
    const float f    = lua_tonumber(L, 2);
    if (!list || f < 0.01F)
        return 0;
    addresses = std::string(list) + " ";
    factor    = f;
    cardX     = lua_tonumber(L, 3);
    cardY     = lua_tonumber(L, 4);
    areaTop   = lua_tonumber(L, 5);
    dim       = lua_tonumber(L, 6);
    redraw();
    return 0;
}

// the windows stay moved, the shade goes: they are leaving for home
static int undim(lua_State*) {
    dim = 0;
    redraw();
    return 0;
}

static int clear(lua_State*) {
    if (!addresses.empty()) {
        addresses.clear();
        dim = 0;
        redraw();
    }
    return 0;
}

static int kbd(lua_State* L) {
    kbdTop = lua_tonumber(L, 1);
    kbdCards.clear();
    for (int i = 2; i + 3 <= lua_gettop(L); i += 4) {
        const SCard card{(float)lua_tonumber(L, i), (float)lua_tonumber(L, i + 1), (float)lua_tonumber(L, i + 2), (float)lua_tonumber(L, i + 3)};
        if (card.factor >= 0.01F)
            kbdCards.push_back(card);
    }
    if (kbdCards.empty())
        return 0;
    kbdOn = true;
    keyboardAway(true);
    redraw();
    return 0;
}

// the real keyboard is itself again (one that was hidden meanwhile is gone, and stays so)
static int kbdclear(lua_State*) {
    if (kbdOn) {
        kbdOn = false;
        keyboardAway(false);
        redraw();
    }
    return 0;
}

APICALL EXPORT std::string PLUGIN_API_VERSION() {
    return HYPRLAND_API_VERSION;
}

APICALL EXPORT PLUGIN_DESCRIPTION_INFO PLUGIN_INIT(HANDLE handle) {
    if (std::string(__hyprland_api_get_hash()) != __hyprland_api_get_client_hash())
        throw std::runtime_error("hpnav: built for another Hyprland");
    stageListener = Event::bus()->m_events.render.stage.listen(onStage);
    HyprlandAPI::addLuaFunction(handle, "hpnav", "set", set);
    HyprlandAPI::addLuaFunction(handle, "hpnav", "undim", undim);
    HyprlandAPI::addLuaFunction(handle, "hpnav", "clear", clear);
    HyprlandAPI::addLuaFunction(handle, "hpnav", "kbd", kbd);
    HyprlandAPI::addLuaFunction(handle, "hpnav", "kbdclear", kbdclear);
    return {"hpnav", "hyprphone: the app window follows the card", "hyprphone", "1.0"};
}

APICALL EXPORT void PLUGIN_EXIT() {
    addresses.clear();
    kbdclear(nullptr);
    stageListener.reset();
    redraw();
}
