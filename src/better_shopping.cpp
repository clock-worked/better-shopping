// Better Shopping's plugin. It tells the script which rack prompts exist: their id, place and words.
// The script counts, and sets the words with VISE's own native.
// It also moves the script's two-checkmarks picture to where the game draws its own checkmark on a map icon.
// Nothing of the game's is changed.
//
// Events to the script:   better-shopping:rack {"id","x","y","z","words"}   a rack's prompt got its words
//                         better-shopping:gone {"id"}                       the rack is no longer there
// Events from the script: better-shopping:sync {}                           send every rack again
//                         better-shopping:badge {}                       that map picture was made: move it
#include <vise.hpp>

#define WIN32_LEAN_AND_MEAN
#include <windows.h>

#include <algorithm>
#include <array>
#include <atomic>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <string>

namespace {

// Game 1.0.2.1
constexpr uint32_t game_timestamp = 0x6AF783D4;
constexpr uint32_t rack_group = 0xAF7C55A7;  // the name every rack's interaction group has
constexpr uint32_t rack_option = 0x86466347; // the action of its "browse" option; a second one is the other character's
constexpr uint64_t add_group_rva = 0x04504DD0;    // PLAYER::_REGISTER_INTERACTION_GROUP
constexpr uint64_t add_option_rva = 0x044FBFC0;   // PLAYER::_ADD_INTERACTION_OPTION
constexpr uint64_t remove_group_rva = 0x0450A780; // PLAYER::_UNREGISTER_INTERACTION_GROUP
constexpr uint64_t set_label_rva = 0x045077B0;    // PLAYER::_SET_PLAYER_ACTION_PROMPT_LABEL_TEXT
constexpr uint64_t set_words_rva = 0x020F48D0;    // what set_label ends in: (interaction id, finished words)
constexpr uint64_t find_picture_rva = 0x01CC3750; // a map picture's record by its hash; VISE answers here for ours
constexpr uint32_t game_check = 0x4D077743;       // BLIP_OVERLAY_COMPLETE
constexpr uint32_t two_checks = 0xF0619F73;       // Icons.TWO_CHECKS
constexpr size_t record_offset = 0x10;            // four floats: how far off the icon's middle it is drawn
constexpr uint8_t add_group_bytes[] = {0x41, 0x56, 0x56, 0x57, 0x55, 0x53, 0x48, 0x81, 0xEC, 0x80, 0x00, 0x00, 0x00};
constexpr uint8_t small_bytes[] = {0x56, 0x57, 0x48, 0x83, 0xEC, 0x28, 0x83, 0x79, 0x10, 0x00};
constexpr uint8_t set_label_bytes[] = {0x56, 0x48, 0x83, 0xEC, 0x30, 0x83, 0x79, 0x10, 0x00, 0x48, 0x89, 0xCE};
constexpr uint8_t set_words_bytes[] = {0x41, 0x56, 0x56, 0x57, 0x53, 0x48, 0x83, 0xEC, 0x38, 0x48, 0x89, 0xD3};

struct NativeCall {
    uint64_t* args;
    uint64_t* result;
    int32_t arg_count;
    int32_t reserved;
};
using Native = void(NativeCall*);
using SetWords = void(int32_t, const char*);

struct Rack {
    int32_t group = 0; // 0: free slot
    int32_t option = 0;
    uint32_t action = rack_option;
    float x = 0, y = 0, z = 0;
    char words[128]{};
    bool tell = false; // the script has not heard of these words yet
    bool gone = false;
};

struct Plugin {
    vise::Host host;
    SRWLOCK lock = SRWLOCK_INIT;
    std::array<Rack, 256> racks{};
    std::atomic<bool> running{false};
    Native* add_group = nullptr;
    Native* add_option = nullptr;
    Native* remove_group = nullptr;
    Native* set_label = nullptr;
    SetWords* set_words = nullptr;
    vise_handle_t hooks[5]{};
    vise_handle_t tick{}, sync{}, badge{};
    uint64_t game = 0; // where the game is loaded; the process's own program may be a launcher
} plugin;

// Set while the game itself sets a prompt's words. The script's own words come another way and are not reported.
thread_local bool from_game = false;

struct Lock {
    Lock() { AcquireSRWLockExclusive(&plugin.lock); }
    ~Lock() { ReleaseSRWLockExclusive(&plugin.lock); }
    Lock(const Lock&) = delete;
    Lock& operator=(const Lock&) = delete;
};

// A rack has a slot for its own option, and one more for each other option the game gives it.
Rack* find_action(int32_t group, uint32_t action)
{
    for (Rack& rack : plugin.racks)
        if (group != 0 && rack.group == group && !rack.gone && rack.action == action)
            return &rack;
    return nullptr;
}

Rack* find(int32_t Rack::*key, int32_t id)
{
    if (id != 0)
        for (Rack& rack : plugin.racks)
            if (rack.group != 0 && !rack.gone && rack.*key == id)
                return &rack;
    return nullptr;
}

float part(uint64_t cell, int half)
{
    const auto bits = static_cast<uint32_t>(half ? cell >> 32 : cell);
    float value;
    std::memcpy(&value, &bits, sizeof value);
    return value;
}

void on_add_group(NativeCall* call)
{
    uint64_t name = 0, xy = 0, z = 0;
    if (call->arg_count >= 3) {
        name = call->args[0];
        xy = call->args[1];
        z = call->args[2];
    }
    plugin.add_group(call);
    if (!plugin.running || static_cast<uint32_t>(name) != rack_group)
        return;
    const auto id = static_cast<int32_t>(call->result[0]);
    const Rack rack{id, 0, rack_option, part(xy, 0), part(xy, 1), part(z, 0)};
    if (id == 0 || !std::isfinite(rack.x) || !std::isfinite(rack.y) || !std::isfinite(rack.z))
        return;
    const Lock lock;
    for (Rack& old : plugin.racks)
        if (old.group == id && old.action != rack_option)
            old.gone = true;
    Rack* slot = find_action(id, rack_option);
    if (!slot) {
        const auto free = std::ranges::find(plugin.racks, 0, &Rack::group);
        slot = free == plugin.racks.end() ? nullptr : &*free;
    }
    if (slot)
        *slot = rack;
}

void on_add_option(NativeCall* call)
{
    uint64_t group = 0, action = 0;
    if (call->arg_count >= 2) {
        group = call->args[0];
        action = call->args[1];
    }
    plugin.add_option(call);
    if (!plugin.running || group == 0)
        return;
    const auto id = static_cast<int32_t>(group);
    const auto kind = static_cast<uint32_t>(action);
    const Lock lock;
    const Rack* const main = find_action(id, rack_option);
    if (!main)
        return; // not a rack's group
    Rack* slot = find_action(id, kind);
    if (!slot) {
        const auto free = std::ranges::find(plugin.racks, 0, &Rack::group);
        if (free == plugin.racks.end())
            return;
        slot = &*free;
        *slot = Rack{id, 0, kind, main->x, main->y, main->z};
    }
    slot->option = static_cast<int32_t>(call->result[0]);
}

void on_remove_group(NativeCall* call)
{
    if (plugin.running && call->arg_count >= 1) {
        const Lock lock;
        const auto id = static_cast<int32_t>(call->args[0]);
        for (Rack& rack : plugin.racks)
            if (id != 0 && rack.group == id)
                rack.gone = true;
    }
    plugin.remove_group(call);
}

void on_set_label(NativeCall* call)
{
    from_game = true;
    plugin.set_label(call);
    from_game = false;
}

void on_set_words(int32_t id, const char* words)
{
    if (from_game && words && plugin.running) {
        const Lock lock;
        if (Rack* rack = find(&Rack::option, id)) {
            const size_t length = strnlen(words, sizeof rack->words);
            if (length < sizeof rack->words) { // longer than any rack name: leave that prompt alone
                std::memcpy(rack->words, words, length);
                rack->words[length] = 0;
                // of the other options only a character's row matters
                rack->tell = rack->action == rack_option || std::strstr(rack->words, "~BLIP_PICKER_");
            }
        }
    }
    plugin.set_words(id, words);
}

std::string quoted(const char* text)
{
    std::string out = "\"";
    for (; *text; ++text) {
        const auto c = static_cast<unsigned char>(*text);
        if (c == '"' || c == '\\')
            out += '\\';
        if (c >= 0x20)
            out += *text;
    }
    return out + '"';
}

void VISE_CALL on_tick(void*, double)
{
    for (int sent = 0; sent < 16; ++sent) {
        Rack rack;
        {
            const Lock lock;
            const auto next = std::ranges::find_if(plugin.racks, [](const Rack& r) { return r.group != 0 && (r.gone || r.tell); });
            if (next == plugin.racks.end())
                return;
            rack = *next;
            next->tell = false;
            if (next->gone)
                *next = Rack{};
        }
        if (rack.option == 0)
            continue;
        char start[128];
        if (rack.gone) {
            std::snprintf(start, sizeof start, "{\"id\":%d}", rack.option);
            plugin.host.emit_event("better-shopping:gone", start);
        } else {
            std::snprintf(start, sizeof start, "{\"id\":%d,\"x\":%.3f,\"y\":%.3f,\"z\":%.3f,\"words\":", rack.option, rack.x, rack.y, rack.z);
            plugin.host.emit_event("better-shopping:rack", start + quoted(rack.words) + "}");
        }
    }
}

void VISE_CALL on_sync(void *, vise_str_view_t, vise_str_view_t)
{
    const Lock lock;
    for (Rack& rack : plugin.racks)
        rack.tell = rack.group != 0 && rack.words[0] != 0 &&
                    (rack.action == rack_option || std::strstr(rack.words, "~BLIP_PICKER_"));
}

// Gives our picture the offset of the game's checkmark. Says what went wrong, or null.
const char* move_badge(float (&offset)[4])
{
    using FindPicture = uint8_t*(uint32_t);
    const auto find_picture = reinterpret_cast<FindPicture*>(plugin.game + find_picture_rva);
    __try {
        const uint8_t* const from = find_picture(game_check);
        uint8_t* const to = find_picture(two_checks);
        if (!from || !to || from == to)
            return "picture not found";
        std::memcpy(offset, from + record_offset, sizeof offset);
        for (const float value : offset)
            if (!(std::fabs(value) <= 16.0f)) // the icon is 64 wide
                return "the game's offset makes no sense";
        std::memcpy(to + record_offset, offset, sizeof offset);
        return nullptr;
    } __except (EXCEPTION_EXECUTE_HANDLER) {
        return "memory not as expected";
    }
}

void VISE_CALL on_badge(void*, vise_str_view_t, vise_str_view_t)
{
    float offset[4]{};
    const char* const problem = move_badge(offset);
    char line[128];
    if (problem)
        std::snprintf(line, sizeof line, "better-shopping: two checks not moved: %s", problem);
    else
        std::snprintf(line, sizeof line, "better-shopping: two checks moved by %.1f %.1f", offset[0], offset[1]);
    plugin.host.log(problem ? VISE_LOG_WARN : VISE_LOG_INFO, line);
}

template <class Function, size_t N>
vise_status_t hook(uint64_t rva, Function* detour, Function** original, vise_handle_t* handle, const uint8_t (&bytes)[N])
{
    return plugin.host.register_hook(rva, detour, original, handle, bytes);
}

} // namespace

VISE_PLUGIN_ENTRY(const vise_host_api_v1* host, vise_plugin_info_v1* info) try
{
    const vise::Host api(host);
    // Hooks arrived in ABI 1.6; nothing newer is used.
    if (!host || host->size < offsetof(vise_host_api_v1, unregister_hook) + sizeof(host->unregister_hook) ||
        host->abi_major != 1 || host->abi_minor < 6)
        return VISE_ERR_ABI_MISMATCH;
    if (plugin.host)
        return VISE_ERR_ALREADY_REGISTERED;
    if (!api.has_hooks())
        return VISE_ERR_NOT_SUPPORTED;
    if (const auto status = vise::fill_info(info, "better-shopping", "1.0.0", "clock-worked"); status != VISE_OK)
        return status;
    info->abi_minor = 6;
    vise_target_image_info_v1 image{};
    image.size = sizeof image;
    if (api.target_image(&image) != VISE_OK || image.coff_timestamp != game_timestamp) {
        api.log(VISE_LOG_ERROR, "better-shopping: made for game 1.0.2.1, not this one");
        return VISE_ERR_NOT_SUPPORTED;
    }

    plugin.host = api;
    plugin.game = image.base_address;
    auto status = api.register_tick(on_tick, nullptr, &plugin.tick);
    if (status == VISE_OK)
        status = api.subscribe_event("better-shopping:sync", on_sync, nullptr, &plugin.sync);
    if (status == VISE_OK)
        status = api.subscribe_event("better-shopping:badge", on_badge, nullptr, &plugin.badge);
    if (status == VISE_OK)
        status = hook(add_group_rva, on_add_group, &plugin.add_group, &plugin.hooks[0], add_group_bytes);
    if (status == VISE_OK)
        status = hook(add_option_rva, on_add_option, &plugin.add_option, &plugin.hooks[1], small_bytes);
    if (status == VISE_OK)
        status = hook(remove_group_rva, on_remove_group, &plugin.remove_group, &plugin.hooks[2], small_bytes);
    if (status == VISE_OK)
        status = hook(set_label_rva, on_set_label, &plugin.set_label, &plugin.hooks[3], set_label_bytes);
    if (status == VISE_OK)
        status = hook(set_words_rva, on_set_words, &plugin.set_words, &plugin.hooks[4], set_words_bytes);
    if (status != VISE_OK) {
        char line[96];
        std::snprintf(line, sizeof line, "better-shopping: could not start, status %d", static_cast<int>(status));
        api.log(VISE_LOG_ERROR, line);
        for (const auto& handle : plugin.hooks)
            if (handle.id)
                api.unregister_hook(handle);
        if (plugin.sync.id)
            api.unsubscribe_event(plugin.sync);
        if (plugin.badge.id)
            api.unsubscribe_event(plugin.badge);
        if (plugin.tick.id)
            api.unregister_tick(plugin.tick);
        plugin.host = vise::Host(nullptr);
        return status;
    }
    plugin.running = true;
    return VISE_OK;
} catch (...) {
    return VISE_ERR_INTERNAL;
}

VISE_PLUGIN_SHUTDOWN(const vise_host_api_v1*)
{
    plugin.running = false; // VISE has already removed the hooks
}
