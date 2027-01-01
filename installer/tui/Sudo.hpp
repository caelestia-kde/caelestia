#pragma once
#include <string>

namespace Sudo {
    enum class Backend {
        Sudo,
        Su,
    };

    bool prepare(const std::string& password, Backend backend = Backend::Sudo);
    void cleanup();
    int shim_main(const char* socket_path, int argc, char** argv);
    std::string step_token();
    std::string trusted_dir();
}
