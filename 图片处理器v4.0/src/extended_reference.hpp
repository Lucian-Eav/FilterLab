std::wstring htmlText(std::wstring text) {
    std::wstring safe;
    for(wchar_t c:text){
        if(c==L'&')safe+=L"&amp;";
        else if(c==L'<')safe+=L"&lt;";
        else if(c==L'>')safe+=L"&gt;";
        else safe+=c;
    }
    return safe;
}
void appendReference(const std::filesystem::path& dest,const std::filesystem::path& archive,
                     int module, Image comparison,Result& report,std::wostringstream& md,
                     std::wostringstream& html) {
    std::wstring prefix=L"module"+std::to_wstring(module)+L"_";
    html<<L"<h3>MATLAB v3.4.1 固定样本基准</h3><p>下表和图中的各档结果取自旧版对双精度样本的计算。上方的原生实测值使用同一输入的 RGB8 副本。</p>";
    md<<L"### MATLAB v3.4.1 固定样本基准\n\n下表和图来自旧版双精度计算。原生实测值使用同一输入的 RGB8 副本。\n\n|指标|数值|单位|\n|---|---:|---|\n";
    auto metricsFile=prefix+L"metrics.tsv",curvesFile=prefix+L"curves.tsv";
    std::ifstream metrics(archive/metricsFile);
    if(!metrics)throw std::runtime_error(u8"找不到 MATLAB 基准指标。");
    std::string line;std::getline(metrics,line);int count=0;
    html<<L"<details><summary>展开原版全部指标及单位</summary><table><tr><th>指标<th>数值<th>单位</tr>";
    while(std::getline(metrics,line)){
        auto a=line.find('\t'),b=a==line.npos?line.npos:line.find('\t',a+1);
        if(a==line.npos||b==line.npos)continue;
        auto name=wide(line.substr(0,a)),value=wide(line.substr(a+1,b-a-1)),unit=wide(line.substr(b+1));
        html<<L"<tr><td>"<<htmlText(name)<<L"<td>"<<htmlText(value)<<L"<td>"<<htmlText(unit)<<L"</tr>";
        md<<L"|"<<name<<L"|"<<value<<L"|"<<unit<<L"|\n";++count;
    }
    html<<L"</table></details>";
    for(int j=0;j<3;++j){
        std::wstring stem=prefix+(j?L"view"+std::to_wstring(j):L"result");
        std::wstring caption=j?L"MATLAB 对照图 "+std::to_wstring(j):L"MATLAB 参考输出";
        auto image=j?loadImage(archive/(stem+L".png")):std::move(comparison);
        report.extras.emplace_back(stem,std::move(image));
        html<<L"<figure><img style='width:100%;max-height:none' alt='"<<caption<<L"' src='"<<stem<<L".png'><figcaption>"<<caption<<L"</figcaption></figure>";
        md<<L"\n!["<<caption<<L"]("<<stem<<L".png)\n";
    }
    report.note+=L"MATLAB 基准另附 "+std::to_wstring(count)+L" 项指标和两页图。\n";
    std::vector<std::wstring> files={metricsFile,curvesFile};
    if(module==3){files.push_back(L"motion_fir.tsv");files.push_back(L"motion_sweep.tsv");}
    for(const auto& file:files){
        if(!dest.empty())std::filesystem::copy_file(archive/file,dest/file,std::filesystem::copy_options::overwrite_existing);
        html<<L"<a href='"<<file<<L"'>"<<file<<L"</a> ";
        md<<L"\n["<<file<<L"]("<<file<<L")\n";
    }
}
