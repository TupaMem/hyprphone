// hyprphone: Hyprland draws an app's windows where the shell's card is, as Android's
// compositor moves the live window under the finger. The shell (panels/Recents) says
//   hl.plugin.hpnav.set("0xADDR 0xADDR", factor, x, y, top, dim)   each frame of a gesture
//   hl.plugin.hpnav.clear()                                   the windows are themselves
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
#include <hyprland/src/output/Monitor.hpp>
#include <format>
#include <string>
extern "C" {
#include <lua.h>
}

static std::string         addresses;
static float               factor = 1, cardX, cardY, areaTop, dim;
static CHyprSignalListener stageListener;

static void redraw() {
    if (const auto monitor = Desktop::focusState()->monitor())
        g_pHyprRenderer->damageMonitor(monitor);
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
    if (addresses.empty() || !e.context || !e.monitor || (e.stage != RENDER_PRE_WINDOWS && e.stage != RENDER_PRE_WINDOW && e.stage != RENDER_POST_WINDOW))
        return;
    auto& ctx = e.context->get();
    // Only the screen is moved: the cards' own pictures of the windows stay whole (a window's
    // capture is told only by its mode, m_renderingCapture is for workspaces).
    if (ctx.m_mode != Render::RENDER_MODE_NORMAL || ctx.m_renderingCapture || ctx.m_renderingSnapshot)
        return;
    auto& pass = ctx.m_currentPass ? *ctx.m_currentPass : ctx.m_pass;
    if (e.stage == RENDER_PRE_WINDOWS) {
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
    return {"hpnav", "hyprphone: the app window follows the card", "hyprphone", "1.0"};
}

APICALL EXPORT void PLUGIN_EXIT() {
    addresses.clear();
    stageListener.reset();
    redraw();
}
