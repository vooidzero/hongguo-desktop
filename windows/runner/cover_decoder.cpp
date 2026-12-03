#include "cover_decoder.h"
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>
#include <wincodec.h>
#include <wrl/client.h>
#include <stdexcept>
#include <vector>

namespace {
using Microsoft::WRL::ComPtr;
void Check(HRESULT result) {
  if (FAILED(result)) throw result;
}
std::vector<uint8_t> Decode(const std::vector<uint8_t>& bytes) {
  ComPtr<IWICImagingFactory> factory;
  Check(CoCreateInstance(CLSID_WICImagingFactory, nullptr,
                         CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&factory)));
  ComPtr<IWICStream> input;
  Check(factory->CreateStream(&input));
  Check(input->InitializeFromMemory(const_cast<BYTE*>(bytes.data()),
                                    static_cast<DWORD>(bytes.size())));
  ComPtr<IWICBitmapDecoder> decoder;
  Check(factory->CreateDecoderFromStream(input.Get(), nullptr,
                                         WICDecodeMetadataCacheOnDemand, &decoder));
  ComPtr<IWICBitmapFrameDecode> frame;
  Check(decoder->GetFrame(0, &frame));
  UINT width = 0, height = 0;
  Check(frame->GetSize(&width, &height));
  if (!width || !height || static_cast<uint64_t>(width) * height > 4000000) {
    throw E_INVALIDARG;
  }
  ComPtr<IStream> output;
  Check(CreateStreamOnHGlobal(nullptr, TRUE, &output));
  ComPtr<IWICBitmapEncoder> encoder;
  Check(factory->CreateEncoder(GUID_ContainerFormatPng, nullptr, &encoder));
  Check(encoder->Initialize(output.Get(), WICBitmapEncoderNoCache));
  ComPtr<IWICBitmapFrameEncode> png;
  Check(encoder->CreateNewFrame(&png, nullptr));
  Check(png->Initialize(nullptr));
  Check(png->SetSize(width, height));
  WICPixelFormatGUID format = GUID_WICPixelFormat32bppBGRA;
  Check(png->SetPixelFormat(&format));
  ComPtr<IWICFormatConverter> converter;
  Check(factory->CreateFormatConverter(&converter));
  Check(converter->Initialize(frame.Get(), format, WICBitmapDitherTypeNone,
                              nullptr, 0, WICBitmapPaletteTypeCustom));
  Check(png->WriteSource(converter.Get(), nullptr));
  Check(png->Commit());
  Check(encoder->Commit());
  STATSTG stat{};
  Check(output->Stat(&stat, STATFLAG_NONAME));
  if (stat.cbSize.QuadPart > 16000000) throw E_INVALIDARG;
  std::vector<uint8_t> result(static_cast<size_t>(stat.cbSize.QuadPart));
  LARGE_INTEGER start{};
  Check(output->Seek(start, STREAM_SEEK_SET, nullptr));
  ULONG read = 0;
  Check(output->Read(result.data(), static_cast<ULONG>(result.size()), &read));
  if (read != result.size()) throw E_FAIL;
  return result;
}
}  // namespace

void RegisterCoverDecoder(flutter::BinaryMessenger* messenger) {
  flutter::MethodChannel<flutter::EncodableValue> channel(
      messenger, "hongguo/cover_image",
      &flutter::StandardMethodCodec::GetInstance());
  channel.SetMethodCallHandler([](const auto& call, auto result) {
    if (call.method_name() != "decode") {
      result->NotImplemented();
      return;
    }
    const auto* bytes = call.arguments()
        ? std::get_if<std::vector<uint8_t>>(call.arguments()) : nullptr;
    if (!bytes || bytes->empty() || bytes->size() > 8 * 1024 * 1024) {
      result->Error("invalid_image", "Invalid cover data");
      return;
    }
    try {
      result->Success(flutter::EncodableValue(Decode(*bytes)));
    } catch (HRESULT error) {
      result->Error("system_decode_failed",
                    "Windows could not decode this cover. Check HEIF/HEVC image extensions.",
                    flutter::EncodableValue(static_cast<int64_t>(error)));
    } catch (const std::exception&) {
      result->Error("system_decode_failed", "Cover decoding failed");
    }
  });
}
