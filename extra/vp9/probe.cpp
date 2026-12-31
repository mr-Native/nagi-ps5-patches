#include <windows.h>
#include <dxgi.h>
#include <cstdio>
#include <cstring>
#include "bc250kmd_escape.h"
struct Open { LUID luid; UINT adapter; };
struct VcnKmtEscape { UINT adapter,device,type,flags; void *data; UINT size,context; };
using Call=LONG(WINAPI*)(void*);
int main(int argc,char **argv){
    const bool run=argc==2 && !strcmp(argv[1],"--first-frame");
    if(argc!=1 && !run)return 1;
    IDXGIFactory1 *factory=nullptr;
    if(FAILED(CreateDXGIFactory1(IID_PPV_ARGS(&factory))))return 2;
    auto gdi=LoadLibraryExW(L"gdi32.dll",nullptr,LOAD_LIBRARY_SEARCH_SYSTEM32);
    auto open=(Call)GetProcAddress(gdi,"D3DKMTOpenAdapterFromLuid");
    auto close=(Call)GetProcAddress(gdi,"D3DKMTCloseAdapter");
    auto submit=(Call)GetProcAddress(gdi,"D3DKMTEscape");
    if(!open || !close || !submit)return 3;
    Open info={};
    for(UINT i=0;;i++){
        IDXGIAdapter1 *a=nullptr;
        if(FAILED(factory->EnumAdapters1(i,&a)))break;
        DXGI_ADAPTER_DESC1 desc={};
        HRESULT hr=a->GetDesc1(&desc);
        a->Release();
        if(FAILED(hr) || desc.VendorId!=0x1002)continue;
        printf("DXGI %04x:%04x\n",desc.VendorId,desc.DeviceId);
        if(desc.DeviceId!=0x13fc)continue;
        info.luid=desc.AdapterLuid;
        if(!open(&info) && info.adapter)break;
    }
    factory->Release();
    if(!info.adapter)return 4;
    BC250_ESCAPE_VCN q={};
    auto call=[&](ULONG op){
        q={};q.Magic=BC250_ESCAPE_MAGIC;q.Command=BC250_ESCAPE_RUN_VCN;
        q.AbiVersion=BC250_VCN_ABI;q.Op=op;
        VcnKmtEscape esc={info.adapter,0,0,8,&q,sizeof(q),0};
        LONG k=submit(&esc);
        printf("op=%lu transport=%08lx status=%lu nt=%08lx pci=%04lx flags=%08lx firmware=%08lx marker=%08lx bytes=%lu\n",
               op,k,q.Status,q.NtStatus,q.PciDeviceId,q.Flags,q.FwVersion,q.Reserved,q.OutputBytes);
        return !k && q.Version==BC250_KMD_VERSION && !q.Status && !q.NtStatus;
    };
    bool ok=call(BC250_VCN_OP_QUERY);
    int rc=ok?0:5;
    if(run){
        if(!ok || q.PciDeviceId!=0x13fc || q.Reserved!=BC250_VCN_TRIAL_COOKIE ||
           !(q.Flags&BC250_VCN_CAP_TRIAL)){
            puts("BLOCKED: active KMD does not advertise this PS5 VP9 test. No decode request sent.");
            rc=6;
        }else if(!call(BC250_VCN_OP_TRIAL) || q.Reserved!=BC250_VCN_TRIAL_COOKIE ||
                 q.OutputBytes!=640*360*3/2)rc=7;
        else puts("PASS: KMD reports exact match to embedded 640x360 NV12 reference");
    }
    close(&info.adapter);
    return rc;
}
