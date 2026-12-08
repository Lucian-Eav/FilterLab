#pragma once
#include "photo_chat.hpp"
#include <optional>

namespace ui {
struct PhotoSubjectTask {
    const size_t version;
    Image snapshot;
    std::optional<fl::looks::Subject> result;
    std::atomic_bool done{false};
    winrt::handle cancel{CreateEventW(nullptr, TRUE, FALSE, nullptr)};
    std::thread worker;

    PhotoSubjectTask(size_t version, Image snapshot) : version(version), snapshot(std::move(snapshot)) {
        if (!cancel) throw std::runtime_error("无法创建本地主体识别任务。");
        worker = std::thread([this] {
            try {
                winrt::init_apartment();
                struct Apartment { ~Apartment() { winrt::uninit_apartment(); } } apartment;
                auto bridge = exeFolder() / L"assets/chat/analyze-photo.ps1";
                if (fs::is_regular_file(bridge)) {
                    photochat::ExchangeFiles files;
                    savePng(this->snapshot, files.image);
                    if (photochat::runBridge(bridge, files, false, cancel.get())) {
                        auto response = photochat::readResponse(files.response);
                        if (response.GetNamedBoolean(L"ok")) {
                            std::wstring name{response.GetNamedString(L"subject")};
                            auto profile = winrt::to_string(response.GetNamedString(L"profile"));
                            if (!name.empty() && name.size() <= 64 && name.find_first_of(L"\r\n\t") == name.npos)
                                result = fl::looks::Subject{std::move(name), std::move(profile)};
                        }
                    }
                }
            } catch (...) {
                // The fine-grained model is optional. Keep the local metered suggestion.
            }
            done.store(true);
        });
    }
    void stop() { SetEvent(cancel.get()); }
    ~PhotoSubjectTask() {
        stop();
        if (worker.joinable()) worker.join();
    }
};
}
