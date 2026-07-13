#include "foundation_client.h"
#include <sstream>
#include <iostream>

namespace {
inline void configure_req_socket(zmq::socket_t& sock, int timeout_ms) {
    // Compatible with older cppzmq (no zmq::sockopt / socket_t::set)
    sock.setsockopt(ZMQ_RCVTIMEO, timeout_ms);
    sock.setsockopt(ZMQ_SNDTIMEO, timeout_ms);
    const int linger_ms = 0;
    sock.setsockopt(ZMQ_LINGER, linger_ms);
}
}

static std::string makeMetaJson(double stamp, int w, int h) {
    std::ostringstream ss;
    ss << "{"
       << "\"stamp\":" << stamp << ","
       << "\"width\":" << w << ","
       << "\"height\":" << h
       << "}";
    return ss.str();
}

FoundationClient::FoundationClient(const std::string& endpoint, int jpeg_quality, int timeout_ms)
    : endpoint_(endpoint),
      jpeg_quality_(jpeg_quality),
      timeout_ms_(timeout_ms),
      ctx_(1),
      sock_(ctx_, zmq::socket_type::req) {

    configure_req_socket(sock_, timeout_ms_);
    sock_.connect(endpoint_);
}

void FoundationClient::resetSocket() {
    try {
        sock_.close();
    } catch (...) {
    }
    try {
        sock_ = zmq::socket_t(ctx_, zmq::socket_type::req);
        configure_req_socket(sock_, timeout_ms_);
        sock_.connect(endpoint_);
    } catch (const zmq::error_t& e) {
        std::cerr << "[FoundationClient] resetSocket failed: " << e.what() << std::endl;
    } catch (...) {
        std::cerr << "[FoundationClient] resetSocket failed: unknown exception" << std::endl;
    }
}

bool FoundationClient::encodeJpeg(const cv::Mat& bgr, std::vector<uchar>& out) {
    if (bgr.empty()) return false;
    std::vector<int> params = {cv::IMWRITE_JPEG_QUALITY, jpeg_quality_};
    return cv::imencode(".jpg", bgr, out, params);
}

bool FoundationClient::inferDisparity(const cv::Mat& left_bgr,
                                      const cv::Mat& right_bgr,
                                      double stamp_sec,
                                      cv::Mat& disp_out_float32) {
    disp_out_float32.release();

    if (left_bgr.empty() || right_bgr.empty()) return false;
    if (left_bgr.size() != right_bgr.size()) return false;
    if (left_bgr.type() != CV_8UC3 || right_bgr.type() != CV_8UC3) return false;

    std::vector<uchar> left_jpg, right_jpg;
    if (!encodeJpeg(left_bgr, left_jpg)) return false;
    if (!encodeJpeg(right_bgr, right_jpg)) return false;

    const int w = left_bgr.cols;
    const int h = left_bgr.rows;
    const std::string meta = makeMetaJson(stamp_sec, w, h);

    zmq::message_t m0(meta.size());
    memcpy(m0.data(), meta.data(), meta.size());

    zmq::message_t m1(left_jpg.size());
    memcpy(m1.data(), left_jpg.data(), left_jpg.size());

    zmq::message_t m2(right_jpg.size());
    memcpy(m2.data(), right_jpg.data(), right_jpg.size());

    // send multipart
    try {
        sock_.send(m0, zmq::send_flags::sndmore);
        sock_.send(m1, zmq::send_flags::sndmore);
        sock_.send(m2, zmq::send_flags::none);
    } catch (const zmq::error_t& e) {
        std::cerr << "[FoundationClient] send failed: " << e.what() << std::endl;
        resetSocket();
        return false;
    } catch (...) {
        std::cerr << "[FoundationClient] send failed: unknown exception" << std::endl;
        resetSocket();
        return false;
    }

    // recv multipart
    zmq::message_t r0, r1;
    try {
        const auto ok0 = sock_.recv(r0, zmq::recv_flags::none);
        const auto ok1 = sock_.recv(r1, zmq::recv_flags::none);
        if (!ok0 || !ok1) {
            std::cerr << "[FoundationClient] recv timeout (timeout_ms=" << timeout_ms_ << ")" << std::endl;
            // After a timeout, REQ socket may enter an invalid state (EFSM). Reset it.
            resetSocket();
            return false;
        }
    } catch (const zmq::error_t& e) {
        std::cerr << "[FoundationClient] recv failed: " << e.what() << std::endl;
        resetSocket();
        return false;
    } catch (...) {
        std::cerr << "[FoundationClient] recv failed: unknown exception" << std::endl;
        resetSocket();
        return false;
    }

    std::string rep_meta((char*)r0.data(), r0.size());
    // 简单检查 ok 字段（不引入 JSON 库，先做字符串匹配）
    if (rep_meta.find("\"ok\": true") == std::string::npos &&
        rep_meta.find("\"ok\":true") == std::string::npos) {
        std::cerr << "[FoundationClient] server reply not ok: " << rep_meta << std::endl;
        // Reset to be safe in case server replied with an error and REQ/REP got desynced.
        resetSocket();
        return false;
    }

    // disparity bytes -> cv::Mat float32
    if (r1.size() != (size_t)(w * h * sizeof(float))) {
        std::cerr << "[FoundationClient] bad disp bytes size=" << r1.size()
                  << " expect=" << (w * h * sizeof(float)) << std::endl;
        resetSocket();
        return false;
    }

    disp_out_float32 = cv::Mat(h, w, CV_32F);
    memcpy(disp_out_float32.data, r1.data(), r1.size());
    return true;
}
