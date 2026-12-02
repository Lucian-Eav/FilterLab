// Exercise converted .fl40 files through the same reader and dispatch used
// by the desktop application. Arguments: migration parent and scratch folder.
#include "../src/workspace.hpp"
#include <objbase.h>
#include <iostream>
int wmain(int argc,wchar_t** argv) {
    if(argc!=3)return 2;
    CoInitializeEx(nullptr,COINIT_APARTMENTTHREADED);
    try {
        fl::Library library;
        int count=0;
        for(auto& f:std::filesystem::recursive_directory_iterator(argv[1])) {
            if(f.path().extension()!=L".fl40")continue;
            auto workspace=fl::draft::load(f.path());
            auto req=library.prepare(workspace);
            try {
                auto result=library.run.at(req.id)(req);
                if(result.image.w<=0||result.image.h<=0) throw std::runtime_error("Empty preview");
                if(req.id==L"beads"||f.path().stem()==L"photo_finished"||req.id==L"scan"){
                    auto dir=std::filesystem::path(argv[2])/f.path().parent_path().filename();
                    std::filesystem::create_directories(dir);
                    fl::savePng(result.image,dir/(f.path().stem().wstring()+L".png"));
                }
            } catch(const std::exception& e) {
                std::cerr<<fl::utf8(f.path().filename().wstring())<<" : "<<e.what()<<"\n";throw;
            }
            ++count;
        }
        if(count==0) throw std::runtime_error("No .fl40 found");
        std::cout<<count<<" native drafts loaded and executed.\n";
    } catch(const std::exception& e) {std::cerr<<e.what()<<"\n";CoUninitialize();return 1;}
    CoUninitialize();
    return 0;
}
