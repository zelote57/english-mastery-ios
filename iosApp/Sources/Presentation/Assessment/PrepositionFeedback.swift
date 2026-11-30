import Foundation

enum PrepositionFeedback {
    static func rule(for questionID: UUID) -> String? {
        let rules: [String: String] = [
            "20ecee91-86af-578d-a50a-24cdb4b6e926": "Usa **at** para una hora concreta: *at 9:30 a.m.* No se usa **in** ni **on** para indicar esa hora.",
            "44632f39-c431-58cc-a8b4-5db0a5639785": "Usa **in** con los meses: *in July*. Para un día concreto se usa **on** y para una hora, **at**.",
            "cac326de-fd06-544b-aebf-177e3cf06f8a": "Usa **in** para expresar que algo está dentro de un espacio: *in the envelope*. **On** indicaría una superficie.",
            "4451de3f-3d91-5cb7-b99d-e509abe15cb7": "Usa **on** para un día concreto, incluso con una parte del día: *on Monday morning*. En cambio, decimos *in the morning* sin mencionar el día.",
            "1e9e7ddc-8d3d-5b3e-9ba7-fbad94770ebe": "Usa **at** para señalar un punto donde alguien espera: *at the bus stop*.",
            "2b0fed7a-4536-5511-82e7-e7c2de02539b": "Usa **on** cuando un cuadro está colocado sobre una superficie: *on the wall*. **Picture** y **painting** pueden referirse a un cuadro en este contexto.",
            "fbd240ff-6667-55e2-b114-c848f1899feb": "Usa **on** con un día señalado: *on Christmas Day*. Para un período más amplio se puede usar **at Christmas**.",
            "1dd8d7d3-1861-5985-9495-658721d018da": "Usa **on** para indicar la superficie sobre la que alguien se sienta: *sit on a chair*.",
            "deb419f4-a641-57ec-92a2-72a678756d98": "La expresión fija para esa hora es **at midnight**. El sujeto precede al verbo: *The train arrives at midnight*.",
            "a3720c09-8c28-5338-8ab3-0b488f58b7e6": "Usa **in** para situar una experiencia dentro de una localidad: *in a small village*.",
            "8c0ce58b-9e9a-54fe-a6a4-3bd15cb51fc2": "Usa **on** para indicar contacto con una superficie, incluso el techo: *on the ceiling*.",
            "664840dc-8473-5536-8412-7d597a0813d0": "Usa **at** para una hora concreta: *at five* o *at five o'clock*. En este contexto, *See you* expresa «nos vemos».",
            "628dd741-e0f5-5fdf-9b0c-21b5bf535944": "Usa **in** con una estación del año: *in spring*. Para un día concreto se usa **on**.",
            "aa0c379d-2261-5225-bf3a-cfdc6669631c": "Usa **at** para señalar un punto de encuentro: *at the entrance*. **In** enfatizaría estar dentro de un espacio.",
            "7e92ed47-23e8-50bb-b726-f3722a28e686": "Para un piso de un edificio usa **on**: *on the third floor*. Coloca el sujeto y el verbo antes de la expresión de lugar.",
            "8a1128fb-27e1-57cb-8a5a-cb7e3125b605": "**On time** significa puntual, a la hora prevista. No lo confundas con **in time**, que significa con tiempo suficiente."
        ]
        return rules[questionID.uuidString.lowercased()]
    }
}
