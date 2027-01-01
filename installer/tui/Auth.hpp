#pragma once

#include <string>

namespace Auth {
enum class VerifyStatus {
    Ok,
    WrongPassword,
    NotAllowed,
    Unavailable,
};

std::string find_sudo();
std::string find_su();
bool sudo_cached();
VerifyStatus verify_password_detailed(const std::string& password);
bool verify_password(const std::string& password);
bool verify_su_password(const std::string& password);
std::string find_askpass();
bool run_sudo_askpass(const std::string& helper, bool create_refusing_helper);
bool pam_has_fprintd();
std::string faillock_warning();
bool authorize_in_terminal();
bool authorize_with_askpass();
bool prepare_without_password();
bool authorize_in_terminal_and_prepare();
bool authorize_with_askpass_and_prepare();
void secure_wipe(std::string& value);
} // namespace Auth
