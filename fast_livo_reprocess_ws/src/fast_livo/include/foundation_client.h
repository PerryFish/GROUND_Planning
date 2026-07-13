#pragma once

#include <opencv2/opencv.hpp>
#include <string>
#include <vector>

#include <zmq.hpp>

class FoundationClient {
public:
    explicit FoundationClient(const std::string& endpoint = "tcp://127.0.0.1:5555",
                              int jpeg_quality = 90,
                              int timeout_ms = 2000);

    bool inferDisparity(const cv::Mat& left_bgr,
                        const cv::Mat& right_bgr,
                        double stamp_sec,
                        cv::Mat& disp_out_float32); // CV_32F HxW

private:
    std::string endpoint_;
    int jpeg_quality_;
    int timeout_ms_;

    zmq::context_t ctx_;
    zmq::socket_t sock_;

    void resetSocket();

    bool encodeJpeg(const cv::Mat& bgr, std::vector<uchar>& out);
};
