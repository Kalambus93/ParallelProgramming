#include <iostream>
#include <vector>
#include <string>
#include <fstream>
#include <chrono>
#include <stdexcept>
#include <iomanip>
#include <filesystem>
#include <cuda_runtime.h>

#define CUDA_CHECK(call)                                           \
    do                                                             \
    {                                                              \
        cudaError_t err__ = (call);                                \
        if (err__ != cudaSuccess)                                  \
        {                                                          \
            throw std::runtime_error(std::string("CUDA error: ") + \
                                     cudaGetErrorString(err__));   \
        }                                                          \
    } while (0)

__global__ void productMatrixKernel(const int *A, const int *B,
                                    long long *C, int size)
{
    int row = blockIdx.y * blockDim.y + threadIdx.y;
    int col = blockIdx.x * blockDim.x + threadIdx.x;

    if (row < size && col < size)
    {
        long long sum = 0;
        for (int k = 0; k < size; ++k)
        {
            sum += static_cast<long long>(A[row * size + k]) *
                   static_cast<long long>(B[k * size + col]);
        }
        C[row * size + col] = sum;
    }
}

void loadMatrix(std::vector<int> &vec, const std::string &filename)
{
    std::ifstream file(filename);
    if (!file)
        throw std::runtime_error("Не удалось открыть файл: " + filename);

    vec.clear();
    int number;
    while (file >> number)
        vec.push_back(number);
}

void runCudaMatrixMult(const std::vector<int> &A,
                       const std::vector<int> &B,
                       std::vector<long long> &C,
                       int size)
{
    const size_t n2 = static_cast<size_t>(size) * size;

    if (A.size() != n2 || B.size() != n2)
        throw std::runtime_error(
            "Неверный размер входных матриц для n = " + std::to_string(size) +
            ": ожидалось " + std::to_string(n2) + " элементов, получено A=" +
            std::to_string(A.size()) + ", B=" + std::to_string(B.size()));

    C.assign(n2, 0);

    const size_t bytes_int = n2 * sizeof(int);
    const size_t bytes_ll = n2 * sizeof(long long);

    int *d_A = nullptr;
    int *d_B = nullptr;
    long long *d_C = nullptr;

    CUDA_CHECK(cudaMalloc(reinterpret_cast<void **>(&d_A), bytes_int));
    CUDA_CHECK(cudaMalloc(reinterpret_cast<void **>(&d_B), bytes_int));
    CUDA_CHECK(cudaMalloc(reinterpret_cast<void **>(&d_C), bytes_ll));

    try
    {
        CUDA_CHECK(cudaMemcpy(d_A, A.data(), bytes_int, cudaMemcpyHostToDevice));
        CUDA_CHECK(cudaMemcpy(d_B, B.data(), bytes_int, cudaMemcpyHostToDevice));

        dim3 threads(16, 16);
        dim3 blocks((size + threads.x - 1) / threads.x,
                    (size + threads.y - 1) / threads.y);

        productMatrixKernel<<<blocks, threads>>>(d_A, d_B, d_C, size);

        CUDA_CHECK(cudaGetLastError());
        CUDA_CHECK(cudaDeviceSynchronize());

        CUDA_CHECK(cudaMemcpy(C.data(), d_C, bytes_ll, cudaMemcpyDeviceToHost));
    }
    catch (...)
    {
        cudaFree(d_A);
        cudaFree(d_B);
        cudaFree(d_C);
        throw;
    }

    CUDA_CHECK(cudaFree(d_A));
    CUDA_CHECK(cudaFree(d_B));
    CUDA_CHECK(cudaFree(d_C));
}

void saveResult(const std::vector<long long> &C,
                const std::string &filename,
                int size,
                long long time_ms)
{
    std::ofstream file(filename, std::ios::app);
    if (!file)
        throw std::runtime_error("Ошибка записи в файл: " + filename);

    file << "#Время: " << time_ms << " ms\n";
    file << "#Элементов: " << static_cast<long long>(size) * size << "\n\n";

    for (int i = 0; i < size; ++i)
    {
        for (int j = 0; j < size; ++j)
            file << std::setw(12) << C[static_cast<size_t>(i) * size + j];
        file << "\n";
    }

    std::cout << "Сохранено в " << filename
              << " (n = " << size << ", " << time_ms << " ms)\n";
}

int main()
{
    try
    {
        std::filesystem::create_directory("result");

        const std::vector<int> sizes = {200, 400, 800, 1200, 1600, 2000};
        constexpr int kRuns = 5;

        std::cout << "Запуск вычислений на GPU...\n";

        for (int n : sizes)
        {
            const std::string path1 = "data/m" + std::to_string(n) + "_1.txt";
            const std::string path2 = "data/m" + std::to_string(n) + "_2.txt";

            std::cout << "\n=== n = " << n << " ===\n";
            std::cout << "Загрузка данных...\n";

            std::vector<int> mat1, mat2;
            loadMatrix(mat1, path1);
            loadMatrix(mat2, path2);

            {
                std::vector<long long> warmup;
                runCudaMatrixMult(mat1, mat2, warmup, n);
            }

            long long total_ms = 0;

            for (int i = 0; i < kRuns; ++i)
            {
                auto start = std::chrono::steady_clock::now();

                std::vector<long long> result;
                runCudaMatrixMult(mat1, mat2, result, n);

                auto end = std::chrono::steady_clock::now();

                long long time_ms =
                    std::chrono::duration_cast<std::chrono::milliseconds>(
                        end - start)
                        .count();
                total_ms += time_ms;

                saveResult(result,
                           "result/result" + std::to_string(n) + ".txt",
                           n,
                           time_ms);
            }

            std::cout << "Среднее время для n = " << n << ": "
                      << static_cast<double>(total_ms) / kRuns << " ms\n";
        }

        std::cout << "\nВсе вычисления завершены успешно.\n";
    }
    catch (const std::exception &e)
    {
        std::cerr << "\nОшибка: " << e.what() << "\n";
        return 1;
    }

    return 0;
}