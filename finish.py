"""Последний шаг сборки: вписывает api_hash в готовое приложение вместо заглушки. Сама сборка и её кэш настоящего ключа не видят.
python3 finish.py <вход.ipa> <выход.ipa>   ключ берётся из TG_API_HASH"""
import os, sys, zipfile

STUB = b"ghostghostghostghostghostghostgh"


def main(src: str, dst: str, key: bytes) -> int:
    if len(key) != 32 or not all(c in b"0123456789abcdef" for c in key):
        raise SystemExit("::error::TG_API_HASH должен состоять из 32 знаков 0-9 и a-f, проверь секрет")
    found = 0
    with zipfile.ZipFile(src) as a, zipfile.ZipFile(dst, "w", zipfile.ZIP_DEFLATED, compresslevel=6) as b:
        for i in a.infolist():
            data = a.read(i)
            if n := data.count(STUB):
                data, found = data.replace(STUB, key), found + n
                print("ключ вписан:", i.filename, n)
            b.writestr(i, data)                 # i хранит права и ссылки исходного файла
    if not found:
        raise SystemExit("::error::не нашёл заглушку ключа в приложении")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1], sys.argv[2], os.environ["TG_API_HASH"].strip().encode()))
